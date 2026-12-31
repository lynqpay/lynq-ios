import Foundation

/// A message from the hosted checkout page, decoded from a WKScriptMessage body.
enum CheckoutMessage: Equatable {
    case helloRequest
    case ready(height: Double)
    case resize(height: Double)
    case initFailed(height: Double, error: LynqError)
    case paymentStarted
    case paymentResult(PaymentResult)

    enum PaymentResult: Equatable {
        case succeeded(LynqPayment)
        case processing(LynqPayment)
        /// A decline or failed attempt. The form shows it and the customer may retry.
        case requiresPaymentMethod
    }

    /// Returns nil for anything malformed or unknown; the page is not trusted
    /// to send well-formed data.
    init?(body: Any) {
        guard JSONSerialization.isValidJSONObject(body),
            let data = try? JSONSerialization.data(withJSONObject: body),
            let envelope = try? JSONDecoder().decode(Envelope.self, from: data)
        else { return nil }

        switch envelope.type {
        case "lynq:host_hello_request":
            self = .helloRequest
        case "lynq:ready":
            guard let height = envelope.payload?.height else { return nil }
            self = .ready(height: height)
        case "lynq:resize":
            guard let height = envelope.payload?.height else { return nil }
            self = .resize(height: height)
        case "lynq:init_failed":
            guard let payload = envelope.payload, let height = payload.height,
                let failure = payload.error, let code = failure.code
            else { return nil }
            self = .initFailed(
                height: height, error: Self.error(for: code, retryable: failure.retryable ?? false))
        case "lynq:payment_started":
            self = .paymentStarted
        case "lynq:payment_result":
            guard let payload = envelope.payload, let status = payload.status,
                let id = payload.paymentIntentId
            else { return nil }
            let payment = LynqPayment(paymentIntentId: id, paymentMethod: payload.paymentMethod?.summary)
            switch status {
            case "succeeded": self = .paymentResult(.succeeded(payment))
            case "processing": self = .paymentResult(.processing(payment))
            case "requires_payment_method": self = .paymentResult(.requiresPaymentMethod)
            default: return nil
            }
        default:
            return nil
        }
    }

    /// Same wording as Lynq.js, so merchants see one set of messages.
    static func error(for code: String, retryable: Bool) -> LynqError {
        let unavailable = { (message: String) in
            LynqError(.checkoutUnavailable, message, retryable: retryable)
        }
        switch code {
        case "payment_intent_not_found":
            return LynqError(
                .checkoutSessionUnavailable,
                "The Payment Intent can no longer be paid. Check its status on your server.")
        case "config_error": return unavailable("The publishable key or client secret is missing or malformed.")
        case "auth_error": return unavailable("The publishable key or client secret was rejected.")
        case "no_payment_methods": return unavailable("No payment methods are enabled for this account.")
        case "network_error": return unavailable("The checkout could not reach the Lynq API.")
        case "api_error": return unavailable("The Lynq API returned an error.")
        default: return unavailable("The checkout hit an unexpected error.")
        }
    }

    private struct Envelope: Decodable {
        let type: String
        let payload: Payload?
    }

    private struct Payload: Decodable {
        let height: Double?
        let error: Failure?
        let status: String?
        let paymentIntentId: String?
        let paymentMethod: Method?
    }

    private struct Failure: Decodable {
        let code: String?
        let retryable: Bool?
        // A payment error also arrives under `error`, with a message the form
        // already shows; it is deliberately not decoded.
    }

    private struct Method: Decodable {
        let id: String
        let type: String
        let card: Card?

        struct Card: Decodable {
            let brand: String
            let last4: String
            let expMonth: Int
            let expYear: Int
            let cardholderName: String
        }

        var summary: LynqPayment.PaymentMethod? {
            switch type {
            case "card":
                guard let card else { return nil }
                return .card(
                    id: id,
                    card: LynqPayment.Card(
                        brand: card.brand, last4: card.last4, expMonth: card.expMonth,
                        expYear: card.expYear, cardholderName: card.cardholderName))
            case "idram": return .idram(id: id)
            case "apple_pay": return .applePay(id: id)
            default: return nil
            }
        }
    }
}
