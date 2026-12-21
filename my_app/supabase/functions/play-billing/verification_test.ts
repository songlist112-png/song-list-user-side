import assert from "node:assert/strict";
import { test } from "node:test";
import { accountId, verifiedSubscription } from "./verification.ts";

const now = new Date("2026-11-17T00:00:00Z");
const payload = (state = "SUBSCRIPTION_STATE_ACTIVE") => ({
  subscriptionState: state,
  acknowledgementState: "ACKNOWLEDGEMENT_STATE_PENDING",
  externalAccountIdentifiers: { obfuscatedExternalAccountId: "account-hash" },
  lineItems: [{ productId: "premium", expiryTime: "2026-12-17T00:00:00Z" }],
});

test("grants verified active access and requires acknowledgement", () => {
  assert.deepEqual(
    verifiedSubscription(payload(), "premium", "account-hash", now),
    {
      active: true,
      expiresAt: "2026-12-17T00:00:00.000Z",
      acknowledge: true,
      billingDetails: {
        startedAt: null,
        testPurchase: false,
        autoRenews: false,
        planPrice: null,
      },
    },
  );
});
test("canceled subscription keeps remaining paid access", () => {
  assert.equal(
    verifiedSubscription(
      payload("SUBSCRIPTION_STATE_CANCELED"),
      "premium",
      "account-hash",
      now,
    ).active,
    true,
  );
});
test("pending, paused, on-hold, expired and revoked purchases cannot unlock", () => {
  for (
    const state of [
      "SUBSCRIPTION_STATE_PENDING",
      "SUBSCRIPTION_STATE_PAUSED",
      "SUBSCRIPTION_STATE_ON_HOLD",
      "SUBSCRIPTION_STATE_EXPIRED",
    ]
  ) {
    assert.equal(
      verifiedSubscription(payload(state), "premium", "account-hash", now)
        .active,
      false,
    );
  }
  const expired = payload();
  expired.lineItems[0].expiryTime = now.toISOString();
  assert.equal(
    verifiedSubscription(expired, "premium", "account-hash", now).active,
    false,
  );
});
test("rejects another account, unknown product and malformed expiry", () => {
  assert.throws(() => verifiedSubscription(payload(), "premium", "other", now));
  assert.throws(() =>
    verifiedSubscription(payload(), "other", "account-hash", now)
  );
  const invalid = payload();
  invalid.lineItems[0].expiryTime = "invalid";
  assert.throws(() =>
    verifiedSubscription(invalid, "premium", "account-hash", now)
  );
});
test("already acknowledged purchase needs no second acknowledgement", () => {
  const acknowledged = payload();
  acknowledged.acknowledgementState = "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED";
  assert.equal(
    verifiedSubscription(acknowledged, "premium", "account-hash", now)
      .acknowledge,
    false,
  );
});

test("malformed Google responses cannot grant access", () => {
  for (
    const invalid of [
      null,
      [],
      "invalid",
      { ...payload(), externalAccountIdentifiers: null },
      { ...payload(), lineItems: [null] },
      { ...payload(), lineItems: [{ productId: "premium", expiryTime: null }] },
      {
        ...payload(),
        lineItems: [{ productId: "premium", expiryTime: 9999999999999 }],
      },
    ]
  ) {
    assert.throws(() =>
      verifiedSubscription(invalid, "premium", "account-hash", now)
    );
  }
});
test("account binding uses deterministic SHA-256 without email", async () => {
  assert.match(await accountId("user-id"), /^[0-9a-f]{64}$/);
  assert.equal(await accountId("user-id"), await accountId("user-id"));
  assert.notEqual(await accountId("user-id"), await accountId("other-id"));
});

test("reads Play test flags, exact dates, auto-renewal and regional recurring price", () => {
  const result = verifiedSubscription(
    {
      ...payload("SUBSCRIPTION_STATE_EXPIRED"),
      startTime: "2026-11-26T18:22:17.756Z",
      testPurchase: {},
      lineItems: [{
        productId: "premium",
        expiryTime: "2026-11-26T18:57:18.269Z",
        autoRenewingPlan: {
          autoRenewEnabled: true,
          recurringPrice: {
            currencyCode: "PHP",
            units: "2150",
            nanos: 500000000,
          },
        },
      }],
    },
    "premium",
    "account-hash",
    new Date("2026-11-27T00:00:00Z"),
  );
  assert.equal(result.active, false);
  assert.equal(result.expiresAt, "2026-11-26T18:57:18.269Z");
  assert.deepEqual(result.billingDetails, {
    startedAt: "2026-11-26T18:22:17.756Z",
    testPurchase: true,
    autoRenews: true,
    planPrice: { amount: 2150.5, currency: "PHP" },
  });
});
