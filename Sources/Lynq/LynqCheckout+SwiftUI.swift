import SwiftUI

extension View {
    /// Shows Lynq checkout in a bottom sheet while `item` is non-nil.
    ///
    /// Set `item` to a ``LynqCheckout`` to open the sheet. When the sheet
    /// closes, `item` returns to nil and `onCompletion` runs once. Setting
    /// `item` to nil yourself closes the sheet, except while a payment is being
    /// made.
    public func lynqCheckout(
        item: Binding<LynqCheckout?>,
        onCompletion: @escaping (LynqCheckoutResult) -> Void
    ) -> some View {
        background(CheckoutPresenter(item: item, onCompletion: onCompletion))
    }
}

/// Presents ``LynqCheckoutViewController`` from UIKit, so SwiftUI apps get the
/// same content-sized sheet.
private struct CheckoutPresenter: UIViewControllerRepresentable {
    @Binding var item: LynqCheckout?
    let onCompletion: (LynqCheckoutResult) -> Void

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        let coordinator = context.coordinator
        guard let checkout = item else {
            coordinator.controller?.closeUnlessPaying()
            return
        }
        guard coordinator.presentedID != checkout.id else { return }
        coordinator.presentedID = checkout.id

        let controller = LynqCheckoutViewController(checkout: checkout) { result in
            coordinator.presentedID = nil
            item = nil
            onCompletion(result)
        }
        coordinator.controller = controller
        DispatchQueue.main.async {
            host.present(controller, animated: true)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var presentedID: UUID?
        weak var controller: LynqCheckoutViewController?
    }
}
