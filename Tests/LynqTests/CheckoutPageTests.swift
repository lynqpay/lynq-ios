import XCTest

@testable @_spi(LynqInternal) import Lynq

@MainActor
final class CheckoutPageTests: XCTestCase {
    let base = URL(string: "http://localhost:9/index.html")!

    func preload(_ key: String = "pk_test_abc", _ appearance: LynqAppearance = LynqAppearance()) {
        LynqCheckout.preload(publicKey: key, appearance: appearance, checkoutBaseURL: base)
    }

    func checkout(_ appearance: LynqAppearance = LynqAppearance()) throws -> LynqCheckout {
        var checkout = try LynqCheckout(
            publicKey: "pk_test_abc", clientSecret: "pi_1_secret_2", appearance: appearance)
        checkout.checkoutBaseURL = base
        return checkout
    }

    override func setUp() async throws { _ = CheckoutPage.take(base) }

    func testPreloadedPageIsUsedOnce() throws {
        preload()
        let page = try XCTUnwrap(CheckoutPage.preloaded)
        let url = try checkout().checkoutURL

        XCTAssertTrue(CheckoutPage.take(url) === page)
        XCTAssertNil(CheckoutPage.preloaded)
        XCTAssertFalse(CheckoutPage.take(url) === page)
    }

    func testPreloadingTheSameFormAgainKeepsIt() {
        preload()
        let page = CheckoutPage.preloaded
        preload()
        XCTAssertTrue(CheckoutPage.preloaded === page)
    }

    func testPageWithOtherSettingsIsNotUsed() throws {
        preload()
        let page = CheckoutPage.preloaded
        let url = try checkout(LynqAppearance(theme: .dark)).checkoutURL
        XCTAssertFalse(CheckoutPage.take(url) === page)
        XCTAssertNil(CheckoutPage.preloaded)
    }

    func testSecretKeyIsNotPreloaded() {
        preload("sk_test_abc")
        XCTAssertNil(CheckoutPage.preloaded)
    }

    /// Web content does not run in a package test, so WebKit's callback is
    /// called by hand.
    func failLoading(_ page: CheckoutPage) {
        page.webView(page.webView, didFailProvisionalNavigation: nil, withError: URLError(.notConnectedToInternet))
    }

    func testPageThatCannotLoadIsDropped() throws {
        preload()
        failLoading(try XCTUnwrap(CheckoutPage.preloaded))
        XCTAssertNil(CheckoutPage.preloaded)
    }

    func testFirstFailureIsReportedOnceThePageIsOpened() throws {
        let page = CheckoutPage(url: try checkout().checkoutURL)
        var errors: [LynqError] = []
        page.onFailure = { errors.append($0) }
        failLoading(page)
        XCTAssertEqual(errors, [])

        page.open(clientSecret: "pi_1_secret_2")
        page.webViewWebContentProcessDidTerminate(page.webView)
        XCTAssertEqual(errors.map(\.code), [.checkoutTimeout])
    }
}
