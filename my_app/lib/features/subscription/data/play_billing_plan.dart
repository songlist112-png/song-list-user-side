import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';

class PlayBillingPlan {
  const PlayBillingPlan(this.product, this.period);
  final ProductDetails product;
  final String period;

  static PlayBillingPlan? fromProduct(ProductDetails product) {
    if (product is! GooglePlayProductDetails) return null;
    final index = product.subscriptionIndex;
    final offers = product.productDetails.subscriptionOfferDetails;
    if (index == null || offers == null || index >= offers.length) return null;
    final offer = offers[index];
    // shortcut: regular auto-renewing base plans only; add offer/prepaid disclosures before supporting them.
    if (offer.offerId != null ||
        offer.installmentPlanDetails != null ||
        offer.pricingPhases.length != 1) {
      return null;
    }
    final phase = offer.pricingPhases.single;
    if (phase.recurrenceMode != RecurrenceMode.infiniteRecurring) return null;
    final period = billingPeriodLabel(phase.billingPeriod);
    return period == null ? null : PlayBillingPlan(product, period);
  }
}

String? billingPeriodLabel(String period) {
  final match = RegExp(r'^P([1-9][0-9]*)([DWMY])$').firstMatch(period);
  if (match == null) return null;
  final count = int.parse(match.group(1)!);
  final unit = {
    'D': 'day',
    'W': 'week',
    'M': 'month',
    'Y': 'year',
  }[match.group(2)]!;
  return count == 1 ? unit : '$count ${unit}s';
}
