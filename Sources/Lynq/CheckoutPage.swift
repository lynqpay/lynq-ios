import UIKit
import WebKit

/// The hosted checkout page in its own web view, with no view controller yet.
///
/// The page asks the app for the client secret when it has loaded. Preloading
/// builds on that: a page may load before there is a payment, and its question
/// waits here until ``open(clientSecret:)`` answers it.
@MainActor
final class CheckoutPage: NSObject {
    /// A preloaded page older than this is not used, so an app left open does
    /// not show an outdated form.
    static let maximumAge: TimeInterval = 30 * 60

    private(set) static var preloaded: CheckoutPage?

    let url: URL
    let webView: WKWebView
    var onMessage: ((CheckoutMessage) -> Void)?
    var onFailure: ((LynqError) -> Void)?

    private let createdAt = Date()
    private var clientSecret: String?
    private var pendingHello: ((Any?, String?) -> Void)?
    private var helloAnswered = false
    private var failure: LynqError?

    init(url: URL) {
        self.url = url
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // As wide as the sheet will be, so a preloaded form is already laid out.
        webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 600),
            configuration: configuration)
        super.init()

        configuration.userContentController.addScriptMessageHandler(
            WeakMessageHandler(self), contentWorld: .page, name: "lynq")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.load(URLRequest(url: url))
    }

    // MARK: - Preloading

    static func preload(_ url: URL) {
        if let page = preloaded, page.url == url, page.isFresh { return }
        preloaded = CheckoutPage(url: url)
    }

    /// The preloaded page if it is for this address, otherwise a new one.
    static func take(_ url: URL) -> CheckoutPage {
        defer { preloaded = nil }
        if let page = preloaded, page.url == url, page.isFresh { return page }
        return CheckoutPage(url: url)
    }

    private var isFresh: Bool { Date().timeIntervalSince(createdAt) < Self.maximumAge }

    // MARK: - Messages

    /// Gives the page the payment to show. Set `onMessage` and `onFailure` first.
    func open(clientSecret: String) {
        self.clientSecret = clientSecret
        if let failure { onFailure?(failure) }
        answerHello()
    }

    /// Reports the first failure, now or once the page is opened. A preloaded
    /// page that cannot load is dropped; the sheet then loads its own.
    private func fail(_ error: LynqError) {
        guard failure == nil else { return }
        failure = error
        if Self.preloaded === self { Self.preloaded = nil }
        if clientSecret != nil { onFailure?(error) }
    }

    fileprivate func receive(_ message: WKScriptMessage, reply: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, isCheckoutOrigin(message.frameInfo.securityOrigin),
            let decoded = CheckoutMessage(body: message.body)
        else { return reply(nil, nil) }

        if decoded == .helloRequest {
            guard !helloAnswered, pendingHello == nil else { return reply(nil, nil) }
            pendingHello = reply
            answerHello()
        } else {
            reply(nil, nil)
            onMessage?(decoded)
        }
    }

    private func answerHello() {
        guard let clientSecret, let reply = pendingHello else { return }
        pendingHello = nil
        helloAnswered = true
        reply(
            ["clientSecret": clientSecret, "sdkVersion": LynqCheckoutViewController.sdkVersion], nil)
    }

    private func isCheckoutOrigin(_ origin: WKSecurityOrigin) -> Bool {
        origin.protocol == url.scheme && origin.host == url.host && origin.port == (url.port ?? 0)
    }
}

// MARK: - Navigation

extension CheckoutPage: WKNavigationDelegate, WKUIDelegate {
    func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        // Frames inside the form (the bank's 3-D Secure page) may go anywhere
        // the checkout sends them. The sheet itself only ever shows checkout.
        guard action.targetFrame?.isMainFrame == true else { return decisionHandler(.allow) }
        if let target = action.request.url, Self.samePage(target, url) {
            return decisionHandler(.allow)
        }
        if let target = action.request.url, ["http", "https"].contains(target.scheme) {
            UIApplication.shared.open(target)
        }
        decisionHandler(.cancel)
    }

    /// An error page would otherwise load as if it were the form and leave the
    /// customer waiting for the timeout.
    func webView(
        _ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        guard response.isForMainFrame, let status = (response.response as? HTTPURLResponse)?.statusCode,
            status >= 400
        else { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        fail(
            LynqError(
                .checkoutTimeout, "The checkout form could not be loaded (HTTP \(status)).", retryable: true))
    }

    /// Links that open a new window, such as "Secured by Lynq", go to Safari.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let target = action.request.url, target.scheme == "https" {
            UIApplication.shared.open(target)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        fail(LynqError(.checkoutTimeout, "The checkout form could not be loaded.", retryable: true))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Anything typed is gone with the process, and a payment may be in
        // flight, so the merchant must check its status rather than retry.
        fail(LynqError(.checkoutUnavailable, "The checkout stopped unexpectedly.", retryable: false))
    }

    static func samePage(_ a: URL, _ b: URL) -> Bool {
        a.scheme == b.scheme && a.host == b.host && a.port == b.port && a.path == b.path
    }
}

/// WKUserContentController retains its handlers; this keeps it from retaining
/// the page.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var target: CheckoutPage?

    init(_ target: CheckoutPage) { self.target = target }

    func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage,
        replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
    ) {
        guard let target else { return replyHandler(nil, nil) }
        target.receive(message, reply: replyHandler)
    }
}
