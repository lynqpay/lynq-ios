# Demo shop

A small shop app, and the server it gets its payments from.

1. Copy `.env.example` to `.env` and fill in your test-mode keys.
2. Run `node server.mjs` (Node 20.12 or later).
3. Open `LynqDemo.xcodeproj` and run it on an iPhone simulator.

Pay with a [test card](https://docs.lynq.am/go-live/testing#test-cards).

## On an iPhone

The iPhone and this Mac must be on the same Wi-Fi.

1. Set `HOST=0.0.0.0` in `.env` and restart the server.
2. Create `Local.xcconfig` in this folder with your Mac's name and your Apple team:

   ```
   DEMO_SERVER_HOST = Your-Mac.local
   DEVELOPMENT_TEAM = ABCDE12345
   ```

3. Turn on Developer Mode on the iPhone, choose it in Xcode and run. Allow Local
   Network access when the app asks.
