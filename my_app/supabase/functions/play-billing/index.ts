import {
  acknowledgeSubscription,
  googleAccessToken,
  googleSubscription,
  GoogleSubscriptionGone,
} from "./google_api.ts";
import { accountId, verifiedSubscription } from "./verification.ts";

const required = (name: string): string => {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing server configuration: ${name}`);
  return value;
};
const reply = (status: number, data: unknown) =>
  Response.json(data, { status });

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return reply(405, { error: "POST required" });
  try {
    const authorization = request.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return reply(401, { error: "Authentication required" });
    }
    const url = required("SUPABASE_URL");
    const userResponse = await fetch(`${url}/auth/v1/user`, {
      headers: {
        Authorization: authorization,
        apikey: required("SUPABASE_ANON_KEY"),
      },
      signal: AbortSignal.timeout(10000),
    });
    if (!userResponse.ok) {
      return reply(401, { error: "Authentication required" });
    }
    const user = await userResponse.json();
    if (typeof user.id !== "string") {
      return reply(401, { error: "Authentication required" });
    }
    const raw = await request.text();
    if (raw.length > 8192) return reply(413, { error: "Request too large" });
    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return reply(400, { error: "Invalid request" });
    }
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return reply(400, { error: "Invalid request" });
    }
    const allowed = required("PLAY_SUBSCRIPTION_PRODUCT_IDS")
      .split(",")
      .map((value) => value.trim())
      .filter(Boolean);
    const serviceKey = required("SUPABASE_SERVICE_ROLE_KEY");
    const headers = {
      Authorization: `Bearer ${serviceKey}`,
      apikey: serviceKey,
      "Content-Type": "application/json",
    };
    const database = async (path: string, options: RequestInit = {}) => {
      const response = await fetch(`${url}/rest/v1/${path}`, {
        ...options,
        headers,
        signal: AbortSignal.timeout(15000),
      });
      if (!response.ok) throw new Error("Billing persistence failed");
      return response.status === 204 ? null : response.json();
    };
    let purchases: {
      purchase_token: string;
      product_id: string;
      expires_at?: string;
    }[];
    const isPurchase = body.purchaseToken !== undefined ||
      body.productId !== undefined;
    if (isPurchase) {
      if (
        typeof body.purchaseToken !== "string" ||
        !body.purchaseToken.trim() ||
        body.purchaseToken.length > 4096 ||
        typeof body.productId !== "string" ||
        !allowed.includes(body.productId)
      ) {
        return reply(400, { error: "Invalid purchase" });
      }
      purchases = [
        { purchase_token: body.purchaseToken, product_id: body.productId },
      ];
    } else {
      // shortcut: reconcile latest 20 tokens per user; add scheduled reconciliation for large purchase histories.
      purchases = await database(
        `play_subscriptions?user_id=eq.${
          encodeURIComponent(user.id)
        }&select=purchase_token,product_id,expires_at&order=verified_at.desc&limit=20`,
      );
      if (!purchases.length) {
        return reply(200, { verified: true, active: false });
      }
    }
    const credentials = JSON.parse(
      required("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"),
    );
    const accessToken = await googleAccessToken(credentials);
    const expectedAccount = await accountId(user.id);
    let active = false;
    for (const purchase of purchases) {
      if (!allowed.includes(purchase.product_id)) {
        throw new Error("Product no longer allowed");
      }
      const verifiedAt = new Date().toISOString();
      let payload;
      try {
        payload = await googleSubscription(
          accessToken,
          purchase.purchase_token,
        );
      } catch (error) {
        if (
          !(error instanceof GoogleSubscriptionGone) ||
          isPurchase ||
          !purchase.expires_at
        ) {
          throw error;
        }
        await database("rpc/record_play_subscription", {
          method: "POST",
          body: JSON.stringify({
            p_user_id: user.id,
            p_token: purchase.purchase_token,
            p_product: purchase.product_id,
            p_expiry: purchase.expires_at,
            p_active: false,
            p_verified_at: verifiedAt,
          }),
        });
        continue;
      }
      const result = verifiedSubscription(
        payload,
        purchase.product_id,
        expectedAccount,
      );
      await database("rpc/record_play_subscription", {
        method: "POST",
        body: JSON.stringify({
          p_user_id: user.id,
          p_token: purchase.purchase_token,
          p_product: purchase.product_id,
          p_expiry: result.expiresAt,
          p_active: result.active,
          p_billing_details: result.billingDetails,
          p_verified_at: verifiedAt,
        }),
      });
      if (result.acknowledge) {
        await acknowledgeSubscription(
          accessToken,
          purchase.product_id,
          purchase.purchase_token,
        );
      }
      active ||= result.active;
    }
    if (isPurchase && active) {
      // The app hides Play checkout for Stripe subscribers; flag any purchase that
      // still overlaps so support can refund. Best effort: never fails the purchase.
      try {
        const [website] = await database(
          `subscriptions?user_id=eq.${
            encodeURIComponent(user.id)
          }&select=status,stripe_subscription_id`,
        );
        if (
          website?.stripe_subscription_id &&
          ["active", "trial", "past_due"].includes(website.status)
        ) {
          console.warn(JSON.stringify({
            event: "play_purchase_with_active_stripe",
            account: expectedAccount,
          }));
        }
      } catch {
        console.warn("Stripe overlap check unavailable");
      }
    }
    return reply(200, { verified: true, active });
  } catch {
    // Tokens, Google responses and service credentials must never reach logs or clients.
    console.error("Play billing verification failed");
    return reply(503, {
      error:
        "Purchase could not be verified. Please retry or restore purchases.",
    });
  }
});
