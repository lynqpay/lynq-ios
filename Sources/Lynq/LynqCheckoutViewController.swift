import UIKit
import WebKit
import os

/// Shows Lynq's hosted checkout in a bottom sheet that is as tall as the form.
///
/// ```swift
/// let controller = LynqCheckoutViewController(checkout: checkout) { result in … }
/// present(controller, animated: true)
/// ```
///
/// The controller presents itself as a sheet; present it modally and do not
/// change its presentation style. `onCompletion` runs once, after the sheet
/// has closed.
public final class LynqCheckoutViewController: UIViewController {
    public static let sdkVersion = "0.1.0"

    /// How long the form has to load before the checkout gives up.
    static let initializationTimeout: TimeInterval = 15
    /// How long a successful payment stays on screen before the sheet closes.
    static let successDisplayDuration: TimeInterval = 1.2

    private let checkout: LynqCheckout
    private let onCompletion: (LynqCheckoutResult) -> Void
    private let logger = Logger(subsystem: "am.lynq.sdk", category: "checkout")

    private var webView: WKWebView!
    private let skeleton = SkeletonView()
    private let closeButton = UIButton(type: .system)
    /// Room above the form for the close button in the top-right corner.
    private let headerHeight: CGFloat = 36

    private var formHeight: CGFloat?
    private var keyboardHeight: CGFloat = 0
    private var handshakeDone = false
    private var initialized = false
    private var outcome: LynqCheckoutResult?
    private var delivered = false
    private var timeout: Timer?

    public init(checkout: LynqCheckout, onCompletion: @escaping (LynqCheckoutResult) -> Void) {
        self.checkout = checkout
        self.onCompletion = onCompletion
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        if let sheet = sheetPresentationController {
            sheet.detents = [
                .custom(identifier: .lynqContent) { [weak self] context in
                    self?.sheetHeight(maximum: context.maximumDetentValue)
                }
            ]
            sheet.preferredCornerRadius = 16
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit { timeout?.invalidate() }

    // MARK: - Layout

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.background(for: checkout.appearance.theme)
        overrideUserInterfaceStyle = checkout.appearance.theme == .dark ? .dark : .light

        let contentController = WKUserContentController()
        contentController.addScriptMessageHandler(
            WeakMessageHandler(self), contentWorld: .page, name: "lynq")
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController
        configuration.websiteDataStore = .nonPersistent()

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.alpha = 0

        closeButton.setImage(
            UIImage(
                systemName: "xmark",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)),
            for: .normal)
        closeButton.tintColor = .secondaryLabel
        closeButton.accessibilityLabel = "Close"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        for subview in [webView!, skeleton, closeButton] as [UIView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            // A 44pt tap target whose glyph sits 14pt from the top and right edges.
            closeButton.topAnchor.constraint(equalTo: view.topAnchor, constant: -1),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44),

            webView.topAnchor.constraint(equalTo: view.topAnchor, constant: headerHeight),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            skeleton.topAnchor.constraint(equalTo: webView.topAnchor),
            skeleton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            skeleton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])

        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardWillChange(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification, object: nil)

        if checkout.isTestMode {
            for warning in checkout.appearance.validated().warnings {
                logger.warning("\(warning, privacy: .public)")
            }
        }

        timeout = Timer.scheduledTimer(withTimeInterval: Self.initializationTimeout, repeats: false) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.initializationTimedOut() }
        }
        webView.load(URLRequest(url: checkout.checkoutURL))
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed || presentingViewController == nil else { return }
        deliver(outcome ?? .canceled)
    }

    /// The form plus the header, and the keyboard when it is up, capped at the
    /// tallest a sheet can be. Before the form reports its height the skeleton
    /// stands in for it. UIKit adds the bottom safe area to a custom detent
    /// itself, so only the part of the keyboard above it counts.
    private func sheetHeight(maximum: CGFloat) -> CGFloat {
        let bottom = max(0, keyboardHeight - view.safeAreaInsets.bottom)
        let content = formHeight ?? SkeletonView.height
        return min(headerHeight + content + bottom, maximum)
    }

    private func updateSheetHeight(animated: Bool = true) {
        guard let sheet = sheetPresentationController else { return }
        if animated {
            sheet.animateChanges { sheet.invalidateDetents() }
        } else {
            sheet.invalidateDetents()
        }
    }

    @objc private func keyboardWillChange(_ notification: Notification) {
        guard let window = view.window,
            let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        let overlap = max(0, window.bounds.maxY - frame.minY)
        guard overlap != keyboardHeight else { return }
        keyboardHeight = overlap
        updateSheetHeight()
    }

    // MARK: - Messages from the page

    fileprivate func handle(_ message: WKScriptMessage) -> Any? {
        guard message.frameInfo.isMainFrame, isCheckoutOrigin(message.frameInfo.securityOrigin),
            let decoded = CheckoutMessage(body: message.body)
        else { return nil }

        switch decoded {
        case .helloRequest:
            guard !handshakeDone else { return nil }
            handshakeDone = true
            return ["clientSecret": checkout.clientSecret, "sdkVersion": Self.sdkVersion]

        case .ready(let height):
            guard !initialized else { return nil }
            initialized = true
            reveal(height: height)

        case .initFailed(let height, let error):
            guard !initialized else { return nil }
            initialized = true
            // The form shows the customer what went wrong; the merchant hears
            // about it when the sheet closes.
            outcome = .failed(error)
            logger.error("Checkout initialization failed: \(error.code.rawValue, privacy: .public)")
            reveal(height: height)

        case .resize(let height):
            guard initialized else { return nil }
            formHeight = height
            updateSheetHeight()

        case .paymentStarted:
            setPaymentInProgress(true)

        case .paymentResult(let result):
            setPaymentInProgress(false)
            switch result {
            case .succeeded(let payment): finish(.succeeded(payment))
            case .processing(let payment): finish(.processing(payment))
            case .requiresPaymentMethod: break
            }
        }
        return nil
    }

    private func isCheckoutOrigin(_ origin: WKSecurityOrigin) -> Bool {
        let expected = checkout.baseURL
        return origin.protocol == expected.scheme && origin.host == expected.host
            && origin.port == (expected.port ?? 0)
    }

    private func reveal(height: Double) {
        timeout?.invalidate()
        formHeight = height
        updateSheetHeight()
        UIView.animate(withDuration: 0.25) {
            self.webView.alpha = 1
            self.skeleton.alpha = 0
        }
    }

    private func setPaymentInProgress(_ inProgress: Bool) {
        isModalInPresentation = inProgress
        closeButton.isEnabled = !inProgress
    }

    /// Shows the form's own success state briefly, then closes the sheet.
    private func finish(_ result: LynqCheckoutResult) {
        outcome = result
        isModalInPresentation = true
        closeButton.isEnabled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.successDisplayDuration) { [weak self] in
            self?.dismiss(animated: true)
        }
    }

    private func fail(_ error: LynqError) {
        timeout?.invalidate()
        outcome = .failed(error)
        logger.error("\(error.message, privacy: .public)")
        dismiss(animated: true)
    }

    private func initializationTimedOut() {
        guard !initialized else { return }
        fail(LynqError(.checkoutTimeout, "The checkout form did not load in time.", retryable: true))
    }

    private func deliver(_ result: LynqCheckoutResult) {
        guard !delivered else { return }
        delivered = true
        timeout?.invalidate()
        onCompletion(result)
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    static func background(for theme: LynqAppearance.Theme?) -> UIColor {
        theme == .dark
            ? UIColor(red: 0x14 / 255, green: 0x14 / 255, blue: 0x14 / 255, alpha: 1)
            : .white
    }
}

// MARK: - Navigation

extension LynqCheckoutViewController: WKNavigationDelegate, WKUIDelegate {
    public func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        // Frames inside the form (the bank's 3-D Secure page) may go anywhere
        // the checkout sends them. The sheet itself only ever shows checkout.
        guard action.targetFrame?.isMainFrame == true else { return decisionHandler(.allow) }
        if let url = action.request.url, Self.samePage(url, checkout.checkoutURL) {
            return decisionHandler(.allow)
        }
        if let url = action.request.url, ["http", "https"].contains(url.scheme) {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    /// Links that open a new window, such as "Secured by Lynq", go to Safari.
    public func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url, url.scheme == "https" {
            UIApplication.shared.open(url)
        }
        return nil
    }

    public func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        guard !initialized else { return }
        fail(LynqError(.checkoutTimeout, "The checkout form could not be loaded.", retryable: true))
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Anything typed is gone with the process, and a payment may be in
        // flight, so the merchant must check its status rather than retry.
        fail(LynqError(.checkoutUnavailable, "The checkout stopped unexpectedly.", retryable: false))
    }

    static func samePage(_ a: URL, _ b: URL) -> Bool {
        a.scheme == b.scheme && a.host == b.host && a.port == b.port && a.path == b.path
    }
}

extension UISheetPresentationController.Detent.Identifier {
    static let lynqContent = Self("am.lynq.content")
}

/// WKUserContentController retains its handlers; this keeps it from retaining
/// the controller.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var target: LynqCheckoutViewController?

    init(_ target: LynqCheckoutViewController) { self.target = target }

    func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage,
        replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
    ) {
        replyHandler(target?.handle(message), nil)
    }
}
