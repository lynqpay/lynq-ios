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
    /// UIKit takes the bottom safe area out of a shorter detent instead of
    /// adding it, which cut off a one-line message.
    static let minimumHeight: CGFloat = 120

    private let checkout: LynqCheckout
    private let onCompletion: (LynqCheckoutResult) -> Void
    private let logger = Logger(subsystem: "am.lynq.sdk", category: "checkout")

    private let page: CheckoutPage
    private var webView: WKWebView { page.webView }
    private let skeleton = SkeletonView()
    private let closeButton = UIButton(type: .system)
    /// Room above the form for the close button in the top-right corner.
    private let headerHeight: CGFloat = 36

    private var formHeight: CGFloat?
    private var keyboardHeight: CGFloat = 0
    private var initialized = false
    private var outcome: LynqCheckoutResult?
    private var delivered = false
    private var timeout: Timer?

    public init(checkout: LynqCheckout, onCompletion: @escaping (LynqCheckoutResult) -> Void) {
        self.checkout = checkout
        self.onCompletion = onCompletion
        page = CheckoutPage.take(checkout.checkoutURL)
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

        webView.alpha = 0

        closeButton.setImage(
            UIImage(
                systemName: "xmark",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)),
            for: .normal)
        closeButton.tintColor = .secondaryLabel
        closeButton.accessibilityLabel = "Close"
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        for subview in [webView, skeleton, closeButton] as [UIView] {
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
        page.onMessage = { [weak self] in self?.handle($0) }
        page.onFailure = { [weak self] in self?.fail($0) }
        page.open(clientSecret: checkout.clientSecret)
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
        return min(max(headerHeight + content + bottom, Self.minimumHeight), maximum)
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

    private func handle(_ message: CheckoutMessage) {
        switch message {
        case .helloRequest:
            break  // Answered by the page.

        case .ready(let height):
            guard !initialized else { return }
            initialized = true
            reveal(height: height)

        case .initFailed(let height, let error):
            guard !initialized else { return }
            initialized = true
            // The form shows the customer what went wrong; the merchant hears
            // about it when the sheet closes.
            outcome = .failed(error)
            logger.error("Checkout initialization failed: \(error.code.rawValue, privacy: .public)")
            reveal(height: height)

        case .resize(let height):
            guard initialized else { return }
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
        // A payment that already went through stays that way.
        if outcome == nil { outcome = .failed(error) }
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

    /// Closes the sheet for the merchant, unless a payment is being made: its
    /// outcome is still to come, and closing would report a cancellation.
    func closeUnlessPaying() {
        guard !isModalInPresentation else { return }
        dismiss(animated: true)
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

extension UISheetPresentationController.Detent.Identifier {
    static let lynqContent = Self("am.lynq.content")
}
