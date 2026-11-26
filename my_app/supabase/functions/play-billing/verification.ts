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
): { active: boolean; expiresAt: string; acknowledge: boolean } {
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
    expiresAt: expiry.toISOString(),
    acknowledge: active &&
      subscription.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING",
  };
}
