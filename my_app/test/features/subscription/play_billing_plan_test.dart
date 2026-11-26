import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/features/subscription/data/play_billing_plan.dart';

void main() {
  test(
    'renders actual billing periods without guessing unsupported durations',
    () {
      expect(billingPeriodLabel('P1M'), 'month');
      expect(billingPeriodLabel('P3M'), '3 months');
      expect(billingPeriodLabel('P1Y'), 'year');
      expect(billingPeriodLabel('P2W'), '2 weeks');
      expect(billingPeriodLabel('P7D'), '7 days');
      expect(billingPeriodLabel('P0M'), isNull);
      expect(billingPeriodLabel('PT1H'), isNull);
      expect(billingPeriodLabel('P1M2D'), isNull);
    },
  );
}
