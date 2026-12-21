export async function accountId(userId: string): Promise<string> {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(userId),
  );
  return [...new Uint8Array(hash)]
    .map((value) => value.toString(16).padStart(2, "0"))
    .join("");
}

export function verifiedSubscription(
  payload: unknown,
  productId: string,
  expectedAccount: string,
  now = new Date(),
): {
  active: boolean;
  expiresAt: string;
  acknowledge: boolean;
  billingDetails: ReturnType<typeof billingDetails>;
} {
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
    throw new Error("Invalid subscription response");
  }
  const subscription = payload as Record<string, unknown>;
  const account = subscription.externalAccountIdentifiers;
  if (
    !account || typeof account !== "object" ||
    !("obfuscatedExternalAccountId" in account) ||
    account.obfuscatedExternalAccountId !==
      expectedAccount
  ) {
    throw new Error("Purchase account does not match");
  }
  const items = subscription.lineItems;
  if (!Array.isArray(items)) throw new Error("Missing subscription items");
  const matching = items.filter((item) => item?.productId === productId);
  if (matching.length !== 1) throw new Error("Unexpected subscription product");
  if (typeof matching[0].expiryTime !== "string") {
    throw new Error("Invalid subscription expiry");
  }
  const expiry = new Date(matching[0].expiryTime);
  if (!Number.isFinite(expiry.getTime())) {
    throw new Error("Invalid subscription expiry");
  }
  const active = typeof subscription.subscriptionState === "string" &&
    [
      "SUBSCRIPTION_STATE_ACTIVE",
      "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
      "SUBSCRIPTION_STATE_CANCELED",
    ].includes(subscription.subscriptionState) && expiry > now;
  return {
    active,
    billingDetails: billingDetails(subscription, matching[0].autoRenewingPlan),
    expiresAt: expiry.toISOString(),
    acknowledge: active &&
      subscription.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING",
  };
}

function billingDetails(subscription: Record<string, unknown>, plan: unknown) {
  const autoRenewingPlan = asRecord(plan);
  const startedAt = typeof subscription.startTime === "string"
    ? Date.parse(subscription.startTime)
    : NaN;
  return {
    startedAt: Number.isFinite(startedAt)
      ? new Date(startedAt).toISOString()
      : null,
    testPurchase: Object.hasOwn(subscription, "testPurchase"),
    autoRenews: autoRenewingPlan?.autoRenewEnabled === true,
    planPrice: playPlanPrice(autoRenewingPlan?.recurringPrice),
  };
}

function playPlanPrice(value: unknown) {
  const price = asRecord(value);
  const currency = price?.currencyCode;
  const units = price?.units ?? "0";
  const nanos = price?.nanos ?? 0;
  if (
    typeof currency !== "string" || !/^[A-Z]{3}$/.test(currency) ||
    typeof units !== "string" || !/^\d+$/.test(units) ||
    typeof nanos !== "number" || !Number.isInteger(nanos) || nanos < 0 ||
    nanos >= 1e9
  ) {
    return null;
  }
  const whole = Number(units);
  return Number.isSafeInteger(whole)
    ? { amount: whole + nanos / 1e9, currency }
    : null;
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}
