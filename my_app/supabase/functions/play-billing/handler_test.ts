import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { accountId } from "./verification.ts";

let handler: (request: Request) => Promise<Response>;
const environment = new Map<string, string>([
  ["SUPABASE_URL", "https://project.example"],
  ["SUPABASE_ANON_KEY", "public-key"],
  ["SUPABASE_SERVICE_ROLE_KEY", "server-key"],
  ["PLAY_SUBSCRIPTION_PRODUCT_IDS", "premium"],
]);
const realFetch = globalThis.fetch;
before(async () => {
  const keys = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const exported = new Uint8Array(
    await crypto.subtle.exportKey("pkcs8", keys.privateKey),
  );
  environment.set(
    "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON",
    JSON.stringify({
      client_email: "test@example.com",
      private_key: `-----BEGIN PRIVATE KEY-----\n${
        btoa(String.fromCharCode(...exported))
      }\n-----END PRIVATE KEY-----`,
    }),
  );
  Object.defineProperty(globalThis, "Deno", {
    configurable: true,
    value: {
      env: { get: (key: string) => environment.get(key) },
      serve: (callback: typeof handler) => {
        handler = callback;
      },
    },
  });
  await import("./index.ts");
});
after(() => {
  globalThis.fetch = realFetch;
  Reflect.deleteProperty(globalThis, "Deno");
});

function request(body: unknown, authenticated = true) {
  return new Request("https://project.example/functions/v1/play-billing", {
    method: "POST",
    headers: authenticated ? { Authorization: "Bearer user-token" } : {},
    body: JSON.stringify(body),
  });
}

test("missing or rejected authentication cannot reach Google or billing persistence", async () => {
  let calls = 0;
  globalThis.fetch = () => {
    calls++;
    return Promise.resolve(Response.json({}, { status: 401 }));
  };
  assert.equal((await handler(request({}, false))).status, 401);
  assert.equal(calls, 0);
  assert.equal((await handler(request({}))).status, 401);
  assert.equal(calls, 1);
});

test("unknown product is rejected before Google lookup", async () => {
  globalThis.fetch = () => Promise.resolve(Response.json({ id: "user-1" }));
  assert.equal(
    (await handler(request({ productId: "other", purchaseToken: "token" })))
      .status,
    400,
  );
});

test("checkout persists before acknowledgement and reconciles access after restart", async () => {
  const calls: string[] = [];
  let record: Record<string, unknown> = {};
  let acknowledged = false;
  let revoked = false;
  const bound = await accountId("user-1");
  globalThis.fetch = (input, options) => {
    const url = String(input);
    calls.push(url);
    if (url.endsWith("/auth/v1/user")) {
      return Promise.resolve(Response.json({ id: "user-1" }));
    }
    if (url === "https://oauth2.googleapis.com/token") {
      return Promise.resolve(Response.json({ access_token: "google-token" }));
    }
    if (url.includes("/subscriptionsv2/")) {
      if (revoked) return Promise.resolve(new Response(null, { status: 410 }));
      return Promise.resolve(Response.json({
        subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
        acknowledgementState: acknowledged
          ? "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED"
          : "ACKNOWLEDGEMENT_STATE_PENDING",
        externalAccountIdentifiers: { obfuscatedExternalAccountId: bound },
        lineItems: [
          { productId: "premium", expiryTime: "2099-01-01T00:00:00Z" },
        ],
      }));
    }
    if (url.includes("/rest/v1/play_subscriptions?")) {
      const owner = new URL(url).searchParams.get("user_id");
      assert.equal(owner, "eq.user-1");
      return Promise.resolve(Response.json([{
        purchase_token: record.p_token,
        product_id: record.p_product,
        expires_at: record.p_expiry,
      }]));
    }
    if (url.endsWith("/rpc/record_play_subscription")) {
      record = JSON.parse(options!.body as string);
      return Promise.resolve(Response.json(null));
    }
    if (url.endsWith(":acknowledge")) {
      acknowledged = true;
      return Promise.resolve(new Response(null, { status: 204 }));
    }
    throw new Error("Unexpected network call");
  };
  const response = await handler(
    request({ productId: "premium", purchaseToken: "token" }),
  );
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { verified: true, active: true });
  assert.equal(record.p_user_id, "user-1");
  assert.equal(record.p_active, true);
  assert.deepEqual(record.p_billing_details, {
    startedAt: null,
    testPurchase: false,
    autoRenews: false,
    planPrice: null,
  });
  assert(
    calls.some((url) => url.includes("/applications/com.takas.songlistapp/")),
  );
  const persistence = calls.findIndex((url) => url.includes("/rpc/"));
  const acknowledgement = calls.findIndex((url) =>
    url.endsWith(":acknowledge")
  );
  assert(persistence >= 0 && persistence < acknowledgement);

  const restored = await handler(request({}));
  assert.equal(restored.status, 200);
  assert.deepEqual(await restored.json(), { verified: true, active: true });

  revoked = true;
  const reconciled = await handler(request({}));
  assert.equal(reconciled.status, 200);
  assert.deepEqual(await reconciled.json(), { verified: true, active: false });
  assert.equal(record.p_active, false);
  assert.equal(calls.filter((url) => url.endsWith(":acknowledge")).length, 1);
});

test("Play purchase during an active Stripe subscription is flagged, not refused", async () => {
  const bound = await accountId("user-1");
  const warnings: string[] = [];
  const realWarn = console.warn;
  console.warn = (message: string) => warnings.push(message);
  globalThis.fetch = (input) => {
    const url = String(input);
    if (url.endsWith("/auth/v1/user")) {
      return Promise.resolve(Response.json({ id: "user-1" }));
    }
    if (url === "https://oauth2.googleapis.com/token") {
      return Promise.resolve(Response.json({ access_token: "google-token" }));
    }
    if (url.includes("/subscriptionsv2/")) {
      return Promise.resolve(Response.json({
        subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
        acknowledgementState: "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",
        externalAccountIdentifiers: { obfuscatedExternalAccountId: bound },
        lineItems: [
          { productId: "premium", expiryTime: "2099-01-01T00:00:00Z" },
        ],
      }));
    }
    if (url.endsWith("/rpc/record_play_subscription")) {
      return Promise.resolve(Response.json(null));
    }
    if (url.includes("/rest/v1/subscriptions?")) {
      return Promise.resolve(Response.json([
        { status: "active", stripe_subscription_id: "sub_web" },
      ]));
    }
    throw new Error("Unexpected network call");
  };
  try {
    const response = await handler(
      request({ productId: "premium", purchaseToken: "token" }),
    );
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { verified: true, active: true });
  } finally {
    console.warn = realWarn;
  }
  assert.deepEqual(warnings.map((warning) => JSON.parse(warning)), [
    { event: "play_purchase_with_active_stripe", account: bound },
  ]);
  assert(!warnings.join().includes("user-1"));
});

test("another account cannot claim token and internal errors stay redacted", async () => {
  let writes = 0;
  globalThis.fetch = (input) => {
    const url = String(input);
    if (url.endsWith("/auth/v1/user")) {
      return Promise.resolve(Response.json({ id: "attacker" }));
    }
    if (url.includes("oauth2")) {
      return Promise.resolve(Response.json({ access_token: "google-token" }));
    }
    if (url.includes("/subscriptionsv2/")) {
      return Promise.resolve(Response.json({
        externalAccountIdentifiers: {
          obfuscatedExternalAccountId: "another-user",
        },
      }));
    }
    writes++;
    throw new Error("sensitive-error");
  };
  const response = await handler(
    request({ productId: "premium", purchaseToken: "secret-token" }),
  );
  assert.equal(response.status, 503);
  assert.equal(writes, 0);
  const body = await response.text();
  assert(!body.includes("secret-token"));
  assert(!body.includes("sensitive-error"));
});
