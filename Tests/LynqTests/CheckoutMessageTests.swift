import XCTest

@testable import Lynq

final class CheckoutMessageTests: XCTestCase {
    func testDecodesLifecycleMessages() {
        XCTAssertEqual(CheckoutMessage(body: ["type": "lynq:host_hello_request"]), .helloRequest)
        XCTAssertEqual(
            CheckoutMessage(body: ["type": "lynq:ready", "payload": ["height": 412]]), .ready(height: 412))
        XCTAssertEqual(
            CheckoutMessage(body: ["type": "lynq:resize", "payload": ["height": 530.5]]),
            .resize(height: 530.5))
        XCTAssertEqual(
            CheckoutMessage(body: ["type": "lynq:payment_started", "payload": [String: Any]()]), .paymentStarted)
    }

    func testMapsInitFailuresLikeLynqJS() {
        let message = CheckoutMessage(body: [
            "type": "lynq:init_failed",
            "payload": ["height": 200, "error": ["code": "payment_intent_not_found", "retryable": false]],
        ])
        guard case .initFailed(200, let error) = message else { return XCTFail("\(String(describing: message))") }
        XCTAssertEqual(error.code, .checkoutSessionUnavailable)

        let network = CheckoutMessage(body: [
            "type": "lynq:init_failed",
            "payload": ["height": 200, "error": ["code": "network_error", "retryable": true]],
        ])
        guard case .initFailed(_, let networkError) = network else { return XCTFail() }
        XCTAssertEqual(networkError.code, .checkoutUnavailable)
        XCTAssertTrue(networkError.retryable)
    }

    func testDecodesPaymentResults() {
        let succeeded = CheckoutMessage(body: [
            "type": "lynq:payment_result",
            "payload": [
                "status": "succeeded",
                "paymentIntentId": "pi_1",
                "paymentMethod": [
                    "id": "pm_1", "type": "card",
                    "card": [
                        "brand": "visa", "last4": "4242", "expMonth": 12, "expYear": 2030,
                        "cardholderName": "Ani Petrosyan",
                    ],
                ],
            ],
        ])
        XCTAssertEqual(
            succeeded,
            .paymentResult(
                .succeeded(
                    LynqPayment(
                        paymentIntentId: "pi_1",
                        paymentMethod: .card(
                            id: "pm_1",
                            card: LynqPayment.Card(
                                brand: "visa", last4: "4242", expMonth: 12, expYear: 2030,
                                cardholderName: "Ani Petrosyan"))))))

        XCTAssertEqual(
            CheckoutMessage(body: [
                "type": "lynq:payment_result",
                "payload": [
                    "status": "requires_payment_method", "paymentIntentId": "pi_1",
                    "error": ["code": "card_declined", "message": "Declined"],
                ],
            ]),
            .paymentResult(.requiresPaymentMethod))
    }

    func testIgnoresUnknownOrMalformedMessages() {
        XCTAssertNil(CheckoutMessage(body: ["type": "lynq:validation", "payload": ["canSubmit": true]]))
        XCTAssertNil(CheckoutMessage(body: ["type": "lynq:ready"]))
        XCTAssertNil(CheckoutMessage(body: ["type": "lynq:payment_result", "payload": ["status": "weird"]]))
        XCTAssertNil(CheckoutMessage(body: "lynq:ready"))
    }
}
