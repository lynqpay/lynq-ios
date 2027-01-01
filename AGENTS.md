# Lynq for iOS Agent Instructions

These instructions apply to the `lynq-ios` repository.

This Swift package shows Lynq's hosted checkout in a bottom sheet. The form is a
web page, `checkout.lynq.am`, in a `WKWebView`; the SDK never sees a card number
or security code. iOS 16+, Swift Package Manager only, no dependencies.

## Commands

```sh
Scripts/test.sh   # unit tests on an iPhone simulator, then builds the demo app
```

`swift test` does not work: the package needs UIKit. In Xcode, choose an iPhone
simulator; with "My Mac", `import UIKit` fails.

Run it before calling a change done. Then open the sheet in the demo: layout,
the keyboard and the web page are not covered by unit tests. `README.md` explains
how to run the demo.

## Structure

- `Sources/Lynq/LynqCheckout.swift`: the public entry point, its validation, the
  page URL and `preload`.
- `Sources/Lynq/CheckoutPage.swift`: the web view, its navigation rules, the
  handshake, and the one preloaded page.
- `Sources/Lynq/LynqCheckoutViewController.swift`: the sheet, its height and
  closing, and the one result.
- `Sources/Lynq/CheckoutMessage.swift`: decodes messages from the page.
- `Example/`: the demo shop and `server.mjs`, which creates its payments.

## Coding principles

- Build only what the task asks for. No options or abstractions for needs that
  do not exist yet.
- Prefer the smallest change that works. Match the surrounding style.
- Comment only a non-obvious "why".
- No dependencies. This code runs inside other companies' apps.
- Check Apple's documentation or the SDK headers before relying on UIKit or
  WebKit behaviour, for every iOS version from 16 up.

## Public API rules

- Every public symbol is a promise to merchants. Adding one is a product
  decision, not a convenience.
- Adding a case to `LynqCheckoutResult` breaks merchants' `switch` statements.
- `LynqError.Code` values are public contract. `message` is English, for logs.
- `checkoutBaseURL` is `@_spi(LynqInternal)`, works only in debug builds and only
  for local hosts. Never document it for merchants.
- Options and error wording match Lynq.js. Invalid appearance values are dropped
  with a warning in test mode and never stop a payment.

## Security rules

- The client secret never appears in a URL or a log. The page asks for it and
  gets it as the reply to its message.
- Accept messages only from the main frame on the checkout's own origin. Treat
  their content as untrusted: anything malformed is ignored.
- The main frame only ever shows the checkout page. Frames inside it may go
  elsewhere, because card authentication needs that; other links open in Safari.
- Never inject scripts into the page. Apple Pay stops working in a web view that
  does.
- Never log message contents. A live key logs no diagnostics beyond failures.
- Reject secret keys (`sk_…`) with a clear error.

## Behaviour that must hold

- `onCompletion` runs exactly once, after the sheet has closed.
- The sheet cannot be closed while a payment is being made.
- A payment that succeeded is never reported as failed, whatever happens next.
- A preloaded page is used once, and only when key, locale and appearance match.
- The sheet is as tall as the form. Side margins come from iOS; the corner radius
  is deliberate.

## Testing

- Bug fixes get a regression test that fails without the fix.
- Web content does not run in a package test. Call the `WKNavigationDelegate`
  method directly, as `CheckoutPageTests` does.

## Releasing

Only release when a human asks for it, and never push a version tag on your own:
merchants can install a version as soon as its tag is pushed.

1. Set `LynqCheckoutViewController.sdkVersion`, update the version in the docs,
   and commit to `main` as `release X.Y.Z`.
2. Run `Scripts/release.sh`. It runs the tests and tags the commit with the
   version in the code, so the two cannot differ.
3. Push with `git push --follow-tags`, then write the GitHub release notes.

## Commits

- Short, lowercase, imperative subject lines, such as `keep short messages from being cut off`.
- One logical change per commit.
- No attribution, co-author, or generated-by lines.
