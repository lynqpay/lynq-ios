# Lynq for iOS

Show Lynq's hosted checkout in your iOS app. The form opens in a bottom sheet
that is as tall as the form, and you get one result when it closes. Card
details stay inside the Lynq checkout page; your app never sees them.

Requires iOS 16 or later. Full guide: [docs.lynq.am](https://docs.lynq.am/build/ios-sdk).

## Install

In Xcode, choose **File → Add Package Dependencies…**, enter this repository's
URL and add the `Lynq` library to your app target.

## Show the checkout

Your server creates a payment intent with your secret key and returns its
client secret to the app. Keep the secret key on your server; the app needs only
your publishable key and the client secret.

```swift
import Lynq
import SwiftUI

struct CartView: View {
    @State private var checkout: LynqCheckout?

    var body: some View {
        Button("Checkout") {
            Task {
                let clientSecret = try await myServer.createPaymentIntent()
                checkout = try LynqCheckout(publicKey: "pk_test_…", clientSecret: clientSecret)
            }
        }
        .lynqCheckout(item: $checkout) { result in
            switch result {
            case .succeeded(let payment):  showOrderPlaced(payment.paymentIntentId)
            case .processing(let payment): showOrderPending(payment.paymentIntentId)
            case .canceled:                break
            case .failed(let error):       showError(error.message)
            }
        }
    }
}
```

In UIKit, present `LynqCheckoutViewController(checkout:onCompletion:)` modally.

Fulfil orders from your verified webhook, not from the result in the app.

## Open the sheet faster

Load the form in the background where the customer is about to pay, such as the
cart. Use the same key, locale and appearance as the checkout itself.

```swift
.task { LynqCheckout.preload(publicKey: "pk_test_…") }
```

This creates no payment. A loaded form is used once, so call it again after a
checkout closes. If you skip it, the sheet loads the form when it opens.

## When the checkout cannot start

If the form cannot be loaded, the sheet closes and you get `.failed` with
`CHECKOUT_TIMEOUT`; show your own message. If the form loads but cannot take a
payment, it tells the customer, and you get `.failed` when they close it. Check
`error.retryable` before offering to try again.

## Options

- `locale`: `.auto` (default, follows the device), `.hy`, `.ru` or `.en`.
- `appearance`: `theme`, `labels`, `colorPrimary`, `colorBackground`,
  `colorText`, `colorBorder`, `colorDanger` and `borderRadius`, the same as
  Lynq.js. An invalid entry is ignored; with a test key the SDK logs why.

## Demo app

`Example/` holds a demo shop app and the small server it gets payment intents
from.

1. Copy `Example/.env.example` to `Example/.env` and fill in your test-mode keys.
2. Run `node Example/server.mjs`.
3. Open `Example/LynqDemo.xcodeproj` and run it on an iPhone simulator.

To run it on an iPhone on the same Wi-Fi:

1. Set `HOST=0.0.0.0` in `Example/.env` and restart the server.
2. Create `Example/Local.xcconfig` with your Mac's name and your Apple team:

   ```
   DEMO_SERVER_HOST = Your-Mac.local
   DEVELOPMENT_TEAM = ABCDE12345
   ```

3. Turn on Developer Mode on the iPhone, choose it in Xcode and run. Allow
   Local Network access when the app asks.

Test cards: any card succeeds, `4000 0000 0000 0002` is declined and
`4000 0000 0000 9995` stays processing.

## Help

Questions or bugs: [support@lynq.am](mailto:support@lynq.am). Report security problems
there too, not in a public issue.

## License

[MIT](LICENSE)
