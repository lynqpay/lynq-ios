// The demo shop's backend. A real merchant's server does the same: it holds the
// secret key, creates a payment intent and hands only the client secret to the
// app. Run with `node server.mjs` (Node 20+); reads keys from .env next to it.
import { createServer } from 'node:http';

process.loadEnvFile(new URL('.env', import.meta.url));

const {
  LYNQ_SECRET_KEY,
  LYNQ_PUBLISHABLE_KEY,
  LYNQ_API_URL = 'https://api.lynq.am/api',
  LYNQ_CHECKOUT_URL,
  HOST = '127.0.0.1',
} = process.env;
if (!LYNQ_SECRET_KEY?.startsWith('sk_test_') || !LYNQ_PUBLISHABLE_KEY?.startsWith('pk_test_')) {
  console.error('Put test-mode keys in Example/.env (see .env.example).');
  process.exit(1);
}

const PORT = 4242;

createServer(async (req, res) => {
  // What the app needs to preload the form. A real app has its publishable key
  // built in.
  if (req.method === 'GET' && req.url === '/config') {
    res.writeHead(200, { 'Content-Type': 'application/json' }).end(
      JSON.stringify({
        publicKey: LYNQ_PUBLISHABLE_KEY,
        checkoutURL: LYNQ_CHECKOUT_URL ?? null,
      }),
    );
    return;
  }

  if (req.method !== 'POST' || req.url !== '/payment-intents') {
    res.writeHead(404).end();
    return;
  }

  // The amount comes from the server's own cart, never from the app.
  const response = await fetch(`${LYNQ_API_URL}/payment-intents`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${LYNQ_SECRET_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      amount: 4850000, // 48,500 AMD, the bag shown in the demo app
      currency: 'AMD',
      orderId: `demo-${Date.now()}`,
    }),
  });
  const body = await response.json();
  if (!response.ok) {
    console.error('Creating the payment intent failed:', response.status, body);
    res.writeHead(502).end();
    return;
  }

  res.writeHead(200, { 'Content-Type': 'application/json' }).end(
    JSON.stringify({
      publicKey: LYNQ_PUBLISHABLE_KEY,
      clientSecret: (body.data ?? body).clientSecret,
      checkoutURL: LYNQ_CHECKOUT_URL ?? null,
    }),
  );
}).listen(PORT, HOST, () => {
  console.log(`Demo server on http://${HOST}:${PORT}`);
});
