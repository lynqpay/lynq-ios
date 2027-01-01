# Lynq for iOS

Accept payments in your iPhone app with [Lynq](https://lynq.am). The SDK opens a ready-made payment form in a bottom sheet over your app and tells you how the payment ended.

**[Integration guide](https://docs.lynq.am/build/ios-sdk)** · [Get test keys](https://dashboard.lynq.am/signup) · [Try the form](https://demo.lynq.am)

![A shop's bag, the Lynq payment sheet with a card filled in, and the shop's confirmation screen](.github/images/checkout.png)

> [!NOTE]
> Lynq is in test mode. You can build and test your whole integration now; live payments are not available yet.

## Features

- **Ready-made form.** Card entry, checks, error messages and the payment itself are built in.
- **Card details stay with Lynq.** They are entered on Lynq's own page, so they never reach your app or your server.
- **Fits your app.** Set the colours, corner radius, labels, and light or dark theme.
- **Armenian, Russian and English.** The form follows the customer's device, or the language you choose.
- **Opens fast.** Preload the form while the customer looks at the cart.
- **Small.** SwiftUI and UIKit, with no other dependencies.

## Requirements

- iOS 16 or later
- A server that creates [Payment Intents](https://docs.lynq.am/build/payment-intents) with your secret key

## Install

In Xcode, choose **File → Add Package Dependencies…** and enter:

```
https://github.com/lynqpay/lynq-ios
```

Add the **Lynq** library to your app target.

## Quick start

Get a client secret from your server, then set `checkout` to open the sheet:

```swift
import Lynq
import SwiftUI

struct CartView: View {
    @State private var checkout: LynqCheckout?

    var body: some View {
        Button("Check out") {
            Task {
                let clientSecret = try await createPaymentIntent() // Your server
                checkout = try LynqCheckout(publicKey: "pk_test_...", clientSecret: clientSecret)
            }
        }
        .lynqCheckout(item: $checkout) { result in
            switch result {
            case .succeeded(let payment):  showOrderPlaced(payment.paymentIntentId)
            case .processing(let payment): showOrderPending(payment.paymentIntentId)
            case .canceled:                break
            case .failed(let error):       showCheckoutFailed(error)
            }
        }
    }
}
```

Using UIKit? Present `LynqCheckoutViewController` instead.

Two rules keep payments safe:

- **Never put your secret key in the app.** It needs only the publishable key, `pk_…`.
- **Ship the order after the webhook, not after this result.** [Verify the webhook](https://docs.lynq.am/build/webhooks) on your server.

The [integration guide](https://docs.lynq.am/build/ios-sdk) covers results and errors, preloading, appearance and test cards.

## Selling digital goods

Apple generally requires In-App Purchase for digital content used inside your app. Use Lynq for physical goods and for services used outside it. See Apple's [review guidelines](https://developer.apple.com/app-store/review/guidelines/#payments).

## Help

Email [support@lynq.am](mailto:support@lynq.am). To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
