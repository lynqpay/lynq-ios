import Foundation

/// How a checkout ended. Delivered once, after the sheet closes.
public enum LynqCheckoutResult: Sendable, Equatable {
    /// The payment succeeded. Fulfil the order from your verified webhook.
    case succeeded(LynqPayment)
    /// The payment is waiting on the processor or the bank. Wait for the webhook.
    case processing(LynqPayment)
    /// The customer closed the sheet without paying. A declined attempt the
    /// customer gave up on also ends here: the form already told them why.
    case canceled
    /// The checkout could not be shown or could not take a payment.
    case failed(LynqError)
}

/// A payment outcome. Contains no card number or security code.
public struct LynqPayment: Sendable, Equatable {
    public let paymentIntentId: String
    /// The payment method used, when available.
    public let paymentMethod: PaymentMethod?

    public enum PaymentMethod: Sendable, Equatable {
        case card(id: String, card: Card)
        case idram(id: String)
        case applePay(id: String)
    }

    /// Non-sensitive card details.
    public struct Card: Sendable, Equatable {
        /// Card network: `visa`, `mastercard`, `arca`, `amex`, `discover`,
        /// `jcb`, `diners` or `unknown`.
        public let brand: String
        public let last4: String
        public let expMonth: Int
        public let expYear: Int
        public let cardholderName: String
    }
}

/// An error from the Lynq SDK. `message` is English, for your logs.
public struct LynqError: Error, Sendable, Equatable {
    public enum Code: String, Sendable {
        /// The publishable key or client secret is missing or malformed.
        case configError = "CONFIG_ERROR"
        /// The checkout form did not load. Show your own message.
        case checkoutTimeout = "CHECKOUT_TIMEOUT"
        /// The payment intent was already paid, cancelled or has expired.
        case checkoutSessionUnavailable = "CHECKOUT_SESSION_UNAVAILABLE"
        /// The checkout loaded but cannot take a payment.
        case checkoutUnavailable = "CHECKOUT_UNAVAILABLE"
    }

    public let code: Code
    public let message: String
    /// Whether showing the checkout again can help.
    public let retryable: Bool

    init(_ code: Code, _ message: String, retryable: Bool = false) {
        self.code = code
        self.message = message
        self.retryable = retryable
    }
}

extension LynqError: LocalizedError {
    public var errorDescription: String? { message }
}
