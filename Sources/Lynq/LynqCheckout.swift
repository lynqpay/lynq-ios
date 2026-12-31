import Foundation

/// A checkout session for one payment intent, shown with
/// ``LynqCheckoutViewController`` or the `.lynqCheckout(item:onCompletion:)`
/// SwiftUI modifier.
public struct LynqCheckout: Identifiable {
    /// The checkout's language.
    public enum Locale: String, Sendable {
        /// Follows the device's languages, falling back to English.
        case auto
        case hy
        case ru
        case en
    }

    public let id = UUID()
    public let publicKey: String
    public let clientSecret: String
    public let locale: Locale
    public let appearance: LynqAppearance

    /// Whether the key addresses Lynq test mode. Test mode prints diagnostics.
    public var isTestMode: Bool { publicKey.hasPrefix("pk_test_") }

    /// Points checkout at a locally running hosted-checkout build. Honoured only
    /// in debug builds and only for `localhost` or `127.0.0.1`. Not public API.
    @_spi(LynqInternal) public var checkoutBaseURL: URL?

    /// - Parameters:
    ///   - publicKey: Your publishable key, `pk_test_…` or `pk_live_…`.
    ///   - clientSecret: The client secret your server got when it created the
    ///     payment intent. Never log or store it.
    ///   - locale: The checkout's language. `.auto` follows the device.
    ///   - appearance: Theme, label position, colours and corner radius.
    /// - Throws: ``LynqError`` with code ``LynqError/Code/configError`` when a
    ///   key or the client secret is missing or malformed.
    public init(
        publicKey: String,
        clientSecret: String,
        locale: Locale = .auto,
        appearance: LynqAppearance = LynqAppearance()
    ) throws {
        let key = try Self.validated(publicKey: publicKey)
        guard clientSecret.wholeMatch(of: #/pi_[A-Za-z0-9]+_secret_[A-Za-z0-9]+/#) != nil else {
            throw LynqError(
                .configError, "clientSecret must be the client secret of a payment intent (pi_…_secret_…).")
        }
        self.publicKey = key
        self.clientSecret = clientSecret
        self.locale = locale
        self.appearance = appearance
    }

    /// Loads the checkout form in the background, so the sheet opens faster.
    ///
    /// Call it where the customer is about to pay, such as the cart, with the
    /// same key, locale and appearance as the checkout itself. It creates no
    /// payment. One loaded form is kept, for one checkout, for up to 30 minutes;
    /// without it the sheet simply loads the form when it opens.
    @MainActor
    public static func preload(
        publicKey: String,
        locale: Locale = .auto,
        appearance: LynqAppearance = LynqAppearance()
    ) {
        preload(publicKey: publicKey, locale: locale, appearance: appearance, checkoutBaseURL: nil)
    }

    /// The same for a locally running hosted-checkout build. Not public API.
    @MainActor
    @_spi(LynqInternal) public static func preload(
        publicKey: String, locale: Locale = .auto, appearance: LynqAppearance = LynqAppearance(),
        checkoutBaseURL: URL?
    ) {
        // A bad key is reported when the checkout is created.
        guard let key = try? validated(publicKey: publicKey) else { return }
        CheckoutPage.preload(
            pageURL(
                base: baseURL(override: checkoutBaseURL), publicKey: key, locale: locale,
                appearance: appearance))
    }

    private static func validated(publicKey: String) throws -> String {
        let key = publicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix("sk_") {
            throw LynqError(
                .configError,
                "publicKey looks like a secret key (sk_…). Secret keys must never be "
                    + "shipped in an app. Pass your publishable key (pk_…) instead and "
                    + "revoke the exposed secret key."
            )
        }
        guard key.wholeMatch(of: #/pk_(test|live)_[A-Za-z0-9]+/#) != nil else {
            throw LynqError(
                .configError, "publicKey must be a Lynq publishable key in the form pk_test_… or pk_live_…")
        }
        return key
    }

    static let productionURL = URL(string: "https://checkout.lynq.am/index.html")!

    /// The page to load. The client secret is never part of it: it reaches the
    /// page through the handshake.
    var checkoutURL: URL {
        Self.pageURL(
            base: Self.baseURL(override: checkoutBaseURL), publicKey: publicKey, locale: locale,
            appearance: appearance)
    }

    private static func pageURL(
        base: URL, publicKey: String, locale: Locale, appearance: LynqAppearance
    ) -> URL {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        var fragment = URLComponents()
        fragment.queryItems =
            [
                URLQueryItem(name: "publicKey", value: publicKey),
                URLQueryItem(name: "locale", value: locale.rawValue),
            ] + appearance.fragmentItems
        components.percentEncodedFragment = fragment.percentEncodedQuery
        return components.url!
    }

    private static func baseURL(override: URL?) -> URL {
        #if DEBUG
            if let override, ["localhost", "127.0.0.1"].contains(override.host) {
                return override
            }
        #endif
        return productionURL
    }
}
