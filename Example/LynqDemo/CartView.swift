import SwiftUI

@_spi(LynqInternal) import Lynq

/// A shop's bag. Everything here is the merchant's own UI; Lynq only appears
/// once Checkout is tapped.
struct CartView: View {
    @State private var checkout: LynqCheckout?
    @State private var loading = false
    @State private var placedOrder: LynqPayment?
    @State private var message: String?

    private static let server: URL = {
        #if targetEnvironment(simulator)
            let host = "127.0.0.1"
        #else
            let host = Bundle.main.object(forInfoDictionaryKey: "DemoServerHost") as? String ?? "127.0.0.1"
        #endif
        return URL(string: "http://\(host):4242")!
    }()
    private static let appearance = LynqAppearance(colorPrimary: "#1d1d1f", borderRadius: "12px")

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            if placedOrder != nil {
                OrderPlacedView {
                    withAnimation(.spring(response: 0.4, dampingFraction: 1)) { placedOrder = nil }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                bag.transition(.opacity)
            }
        }
        .preferredColorScheme(.light)
        .lynqCheckout(item: $checkout) { result in
            switch result {
            case .succeeded(let payment), .processing(let payment):
                withAnimation(.spring(response: 0.45, dampingFraction: 1)) { placedOrder = payment }
            case .canceled:
                break
            case .failed(let error):
                message = error.message
            }
        }
        // Again after each checkout, because a loaded form is used once.
        .task(id: checkout == nil) { if checkout == nil { await preloadCheckout() } }
        .alert("Checkout unavailable", isPresented: .constant(message != nil)) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var bag: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                VStack(spacing: 0) {
                    ForEach(Array(BagItem.all.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Hairline().padding(.leading, 104) }
                        ItemRow(item: item)
                    }
                }
                .padding(.top, 20)
                Hairline().padding(.top, 4)
                PickupRow()
                Hairline()
                Summary()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { checkoutBar }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Acme.inc")
                    .font(.system(size: 17, weight: .heavy))
                    .tracking(-0.3)
                    .foregroundStyle(Ink.primary)
                Spacer()
            }
            .padding(.top, 12)
            Text("Bag")
                .font(.system(size: 40, weight: .bold))
                .tracking(-0.8)
                .foregroundStyle(Ink.primary)
                .padding(.top, 18)
            Text("4 items · ready for pickup today")
                .font(.system(size: 15))
                .foregroundStyle(Ink.secondary)
        }
    }

    private var checkoutBar: some View {
        Button(action: startCheckout) {
            ZStack {
                Text("Check Out").opacity(loading ? 0 : 1)
                if loading { ProgressView().tint(.white) }
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Ink.primary, in: Capsule())
        }
        .buttonStyle(PressStyle())
        .disabled(loading)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background(alignment: .top) {
            Rectangle()
                .fill(.regularMaterial)
                .overlay(alignment: .top) { Hairline() }
                .ignoresSafeArea()
        }
    }

    /// Loads the form while the customer looks at the bag.
    private func preloadCheckout() async {
        let url = Self.server.appendingPathComponent("config")
        guard let (data, _) = try? await URLSession.shared.data(from: url),
            let config = try? JSONDecoder().decode(DemoConfig.self, from: data)
        else { return }
        LynqCheckout.preload(
            publicKey: config.publicKey, appearance: Self.appearance,
            checkoutBaseURL: config.checkoutURL.flatMap(URL.init(string:)))
    }

    /// Asks the shop's server for a payment intent, then opens Lynq checkout.
    private func startCheckout() {
        loading = true
        Task {
            defer { loading = false }
            do {
                var request = URLRequest(url: Self.server.appendingPathComponent("payment-intents"))
                request.httpMethod = "POST"
                let (data, _) = try await URLSession.shared.data(for: request)
                let session = try JSONDecoder().decode(DemoSession.self, from: data)

                var checkout = try LynqCheckout(
                    publicKey: session.publicKey,
                    clientSecret: session.clientSecret,
                    appearance: Self.appearance
                )
                checkout.checkoutBaseURL = session.checkoutURL.flatMap(URL.init(string:))
                self.checkout = checkout
            } catch {
                message = "Start the demo server: node Example/server.mjs (\(error.localizedDescription))"
            }
        }
    }
}

// MARK: - Look

/// Apple's neutral greys: ink for text, a quiet fill for product tiles.
private enum Ink {
    static let primary = Color(red: 0.114, green: 0.114, blue: 0.122)  // #1d1d1f
    static let secondary = Color(red: 0.431, green: 0.431, blue: 0.451)  // #6e6e73
    static let tile = Color(red: 0.961, green: 0.961, blue: 0.969)  // #f5f5f7
    static let hairline = Color.black.opacity(0.08)
}

private struct Hairline: View {
    var body: some View {
        Rectangle().fill(Ink.hairline).frame(height: 0.5)
    }
}

/// A price with the currency code set smaller and grey after the number.
private struct Amount: View {
    let value: String
    var size: CGFloat = 17

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .tracking(size > 20 ? -0.4 : 0)
                .foregroundStyle(Ink.primary)
            Text("AMD")
                .font(.system(size: max(12, size * 0.62), weight: .medium))
                .foregroundStyle(Ink.secondary)
        }
    }
}

private struct BagItem: Identifiable {
    let id: String
    let name: String
    let variant: String
    let quantity: Int
    let price: String
    let symbol: String

    static let all = [
        BagItem(
            id: "lamp", name: "Desk Lamp", variant: "Aluminium", quantity: 1,
            price: "24,000", symbol: "lamp.desk.fill"),
        BagItem(
            id: "headphones", name: "Studio Headphones", variant: "Graphite", quantity: 1,
            price: "18,500", symbol: "headphones"),
        BagItem(
            id: "notebook", name: "Notebook", variant: "A5 · Dotted", quantity: 2,
            price: "6,000", symbol: "book.closed.fill"),
    ]
}

private struct ItemRow: View {
    let item: BagItem

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Ink.tile)
                .frame(width: 88, height: 88)
                .overlay(
                    Image(systemName: item.symbol)
                        .font(.system(size: 36, weight: .regular))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Ink.primary)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Ink.primary)
                Text("\(item.variant) · Qty \(item.quantity)")
                    .font(.system(size: 15))
                    .foregroundStyle(Ink.secondary)
                Amount(value: item.price, size: 16)
                    .padding(.top, 6)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
    }
}

private struct PickupRow: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "bag")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Ink.primary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("Pickup today at Acme Northern Ave")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Ink.primary)
                Text("Ready in about 1 hour · Free")
                    .font(.system(size: 13))
                    .foregroundStyle(Ink.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 18)
    }
}

private struct Summary: View {
    var body: some View {
        VStack(spacing: 10) {
            line("Subtotal") { Amount(value: "48,500", size: 15) }
            line("Pickup") {
                Text("Free").font(.system(size: 15)).foregroundStyle(Ink.primary)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("Total")
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(Ink.primary)
                Spacer()
                Amount(value: "48,500", size: 22)
            }
            .padding(.top, 8)
        }
        .padding(.vertical, 18)
    }

    private func line<V: View>(_ title: String, @ViewBuilder value: () -> V) -> some View {
        HStack {
            Text(title).font(.system(size: 15)).foregroundStyle(Ink.secondary)
            Spacer()
            value()
        }
    }
}

/// Feedback on press, not release, with a critically damped spring.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 1), value: configuration.isPressed)
    }
}

private struct DemoConfig: Decodable {
    let publicKey: String
    let checkoutURL: String?
}

private struct DemoSession: Decodable {
    let publicKey: String
    let clientSecret: String
    let checkoutURL: String?
}

// MARK: - Order placed

private struct OrderPlacedView: View {
    let done: () -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64, weight: .regular))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color(red: 0.204, green: 0.78, blue: 0.349))
                .scaleEffect(appeared ? 1 : 0.5)
                .opacity(appeared ? 1 : 0)

            Text("Thank you.")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Ink.primary)
                .padding(.top, 24)
            Text("Your order is confirmed.\nWe'll let you know when it's ready.")
                .font(.system(size: 17))
                .multilineTextAlignment(.center)
                .foregroundStyle(Ink.secondary)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ForEach(BagItem.all) { item in
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.white)
                            .frame(width: 52, height: 52)
                            .overlay(
                                Image(systemName: item.symbol)
                                    .font(.system(size: 22))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(Ink.primary))
                    }
                    Spacer()
                }
                Hairline()
                row("Pickup", "Acme Northern Ave")
                row("Ready", "In about 1 hour")
                HStack {
                    Text("Paid").font(.system(size: 15)).foregroundStyle(Ink.secondary)
                    Spacer()
                    Amount(value: "48,500", size: 15)
                }
            }
            .padding(18)
            .background(Ink.tile, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 36)
            .offset(y: appeared ? 0 : 16)
            .opacity(appeared ? 1 : 0)

            Spacer()

            Button(action: done) {
                Text("Done")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Ink.primary, in: Capsule())
            }
            .buttonStyle(PressStyle())
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.15)) { appeared = true }
        }
        .accessibilityIdentifier("order-placed")
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Ink.secondary)
            Spacer()
            Text(value).foregroundStyle(Ink.primary)
        }
        .font(.system(size: 15))
    }
}
