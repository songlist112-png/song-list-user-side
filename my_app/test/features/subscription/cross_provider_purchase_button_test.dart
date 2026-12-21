// A user already subscribed through Stripe (web) or Google Play must not be
// offered a second Google Play purchase.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/features/subscription/data/play_billing_plan.dart';
import 'package:my_app/features/subscription/presentation/providers/play_billing_provider.dart';
import 'package:my_app/features/subscription/presentation/widgets/play_billing_actions.dart';

class _Store extends Mock implements InAppPurchase {}

class _ReadyController extends PlayBillingController {
  _ReadyController(InAppPurchase store)
    : super(
        store: store,
        productIds: {'premium'},
        userId: () => 'user-1',
        verify: (_) async => true,
        onVerified: () async {},
      ) {
    state = PlayBillingState(
      plans: [
        PlayBillingPlan(
          ProductDetails(
            id: 'premium',
            title: 'Premium',
            description: 'Premium access',
            price: '₱100',
            rawPrice: 100,
            currencyCode: 'PHP',
          ),
          'month',
        ),
      ],
    );
  }

  @override
  Future<void> load() async {}
}

void main() {
  testWidgets('subscribed user sees no enabled Google Play subscribe button', (
    tester,
  ) async {
    final store = _Store();
    when(() => store.purchaseStream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playBillingProvider.overrideWith((ref) => _ReadyController(store)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PlayBillingActions(
                hasActiveSubscription: true,
                canPurchase: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Plans are hidden entirely for an existing subscriber.
    expect(find.textContaining('Subscribe ·'), findsNothing);
    expect(
      find.textContaining('You already have Premium access'),
      findsOneWidget,
    );
  });
}
