import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/database/local/models/subscription.dart';

void main() {
  test('new local subscription records default to sixty days', () {
    expect(
      Subscription().trialLimitSeconds,
      const Duration(days: 60).inSeconds,
    );
  });
}
