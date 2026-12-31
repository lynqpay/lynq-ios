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
        guard clientSecret.wholeMatch(of: #/pi_[A-Za-z0-9]+_secret_[A-Za-z0-9]+/#) != nil else {
            throw LynqError(
                .configError, "clientSecret must be the client secret of a payment intent (pi_…_secret_…).")
        }
        self.publicKey = key
        self.clientSecret = clientSecret
        self.locale = locale
        self.appearance = appearance
    }

    static let productionURL = URL(string: "https://checkout.lynq.am/index.html")!

    /// The page to load. The client secret is never part of it: it reaches the
    /// page through the handshake.
    var checkoutURL: URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        var fragment = URLComponents()
        fragment.queryItems =
            [
                URLQueryItem(name: "publicKey", value: publicKey),
                URLQueryItem(name: "locale", value: locale.rawValue),
            ] + appearance.fragmentItems
        components.percentEncodedFragment = fragment.percentEncodedQuery
        return components.url!
    }

    var baseURL: URL {
        #if DEBUG
            if let checkoutBaseURL, ["localhost", "127.0.0.1"].contains(checkoutBaseURL.host) {
                return checkoutBaseURL
            }
        #endif
        return Self.productionURL
    }
}
