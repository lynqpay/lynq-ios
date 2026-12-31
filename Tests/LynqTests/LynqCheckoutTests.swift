import XCTest

@testable @_spi(LynqInternal) import Lynq

final class LynqCheckoutTests: XCTestCase {
    let secret = "pi_123abc_secret_xyz789"

    func testRejectsSecretKey() {
        XCTAssertThrowsError(try LynqCheckout(publicKey: "sk_test_abc", clientSecret: secret)) { error in
            XCTAssertEqual((error as? LynqError)?.code, .configError)
            XCTAssertTrue((error as? LynqError)?.message.contains("secret key") == true)
        }
    }

    func testRejectsMalformedKeyAndSecret() {
        XCTAssertThrowsError(try LynqCheckout(publicKey: "pk_prod_abc", clientSecret: secret))
        XCTAssertThrowsError(try LynqCheckout(publicKey: "pk_test_abc", clientSecret: "pi_123"))
        XCTAssertThrowsError(try LynqCheckout(publicKey: "", clientSecret: secret))
    }

    func testModeFollowsKey() throws {
        XCTAssertTrue(try LynqCheckout(publicKey: "pk_test_abc", clientSecret: secret).isTestMode)
        XCTAssertFalse(try LynqCheckout(publicKey: " pk_live_abc ", clientSecret: secret).isTestMode)
    }

    func testURLCarriesSettingsButNeverTheClientSecret() throws {
        let checkout = try LynqCheckout(
            publicKey: "pk_test_abc", clientSecret: secret, locale: .hy,
            appearance: LynqAppearance(theme: .dark, colorPrimary: "#c6f432", borderRadius: "12px"))
        let url = checkout.checkoutURL

        XCTAssertEqual(url.host, "checkout.lynq.am")
        XCTAssertNil(url.query)
        let items = Dictionary(
            uniqueKeysWithValues: URLComponents(string: "x:?\(url.fragment ?? "")")!.queryItems!.map {
                ($0.name, $0.value)
            })
        XCTAssertEqual(items["publicKey"], "pk_test_abc")
        XCTAssertEqual(items["locale"], "hy")
        XCTAssertEqual(items["theme"], "dark")
        XCTAssertEqual(items["colorPrimary"], "#c6f432")
        XCTAssertEqual(items["borderRadius"], "12px")
        XCTAssertFalse(url.absoluteString.contains(secret))
    }

    func testInvalidAppearanceIsDroppedWithAWarning() {
        let appearance = LynqAppearance(colorText: "red", colorBorder: "#e4e4e7", borderRadius: "1rem")
        let (items, warnings) = appearance.validated()
        XCTAssertEqual(items.map(\.name), ["colorBorder"])
        XCTAssertEqual(warnings.count, 2)
    }

    func testCheckoutOverrideOnlyForLocalHosts() throws {
        var checkout = try LynqCheckout(publicKey: "pk_test_abc", clientSecret: secret)
        checkout.checkoutBaseURL = URL(string: "http://localhost:8080/index.html")
        XCTAssertEqual(checkout.checkoutURL.host, "localhost")

        checkout.checkoutBaseURL = URL(string: "https://evil.example/index.html")
        XCTAssertEqual(checkout.checkoutURL.host, "checkout.lynq.am")
    }
}
