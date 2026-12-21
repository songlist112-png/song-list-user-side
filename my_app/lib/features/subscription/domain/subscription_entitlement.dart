enum SubscriptionStatus { trial, active, expired, canceled, pastDue }

class SubscriptionEntitlement {
  const SubscriptionEntitlement({
    required this.plan,
    required this.status,
    required this.lastValidatedAt,
    required this.offlineGraceUntil,
    this.expiresAt,
    this.billingVerified = false,
  });

  final String plan;
  final bool billingVerified;
  final SubscriptionStatus status;
  final DateTime? expiresAt;
  final DateTime lastValidatedAt;
  final DateTime offlineGraceUntil;

  /// The app's own free trial. A paid Stripe trial also has status `trial`
  /// but carries the paid plan's name.
  bool get isAppTrial => status == SubscriptionStatus.trial && plan == 'trial';

  bool canAccessAt(DateTime time) {
    if (status != SubscriptionStatus.trial &&
        status != SubscriptionStatus.active) {
      return false;
    }
    final expiration = expiresAt;
    if (expiration != null && !time.isBefore(expiration)) {
      return false;
    }
    if (time.isBefore(lastValidatedAt.subtract(const Duration(minutes: 5)))) {
      return false;
    }
    return time.isBefore(offlineGraceUntil);
  }

  bool isExpiredAt(DateTime time) {
    final expiration = expiresAt;
    return status == SubscriptionStatus.expired ||
        status == SubscriptionStatus.canceled ||
        status == SubscriptionStatus.pastDue ||
        (expiration != null && !time.isBefore(expiration));
  }

  static SubscriptionStatus parseStatus(String value) => switch (value) {
    'trial' => SubscriptionStatus.trial,
    'active' => SubscriptionStatus.active,
    'expired' => SubscriptionStatus.expired,
    'canceled' => SubscriptionStatus.canceled,
    // Server sends `past_due`; the local cache stores the enum name.
    'past_due' || 'pastDue' => SubscriptionStatus.pastDue,
    _ => throw FormatException('Unsupported subscription status: $value'),
  };
}
