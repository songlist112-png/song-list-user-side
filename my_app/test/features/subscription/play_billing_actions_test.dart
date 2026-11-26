import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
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
  testWidgets('checkout refreshes access only after server verification', (
    tester,
  ) async {
    const productId = 'song_list_premium';
    final product = GooglePlayProductDetails.fromProductDetails(
      const ProductDetailsWrapper(
        description: 'Premium access',
        name: 'Song List Premium',
        productId: productId,
        productType: ProductType.subs,
        title: 'Song List Premium',
        subscriptionOfferDetails: [
          SubscriptionOfferDetailsWrapper(
            basePlanId: 'monthly',
            offerTags: [],
            offerIdToken: 'monthly-offer',
            pricingPhases: [
              PricingPhaseWrapper(
                billingCycleCount: 0,
                billingPeriod: 'P1M',
                formattedPrice: r'$29.99',
                priceAmountMicros: 29990000,
                priceCurrencyCode: 'USD',
                recurrenceMode: RecurrenceMode.infiniteRecurring,
              ),
            ],
          ),
        ],
      ),
    ).single;
    registerFallbackValue(PurchaseParam(productDetails: product));
    final store = _Store();
    final events = StreamController<List<PurchaseDetails>>();
    addTearDown(events.close);
    when(() => store.purchaseStream).thenAnswer((_) => events.stream);
    when(() => store.isAvailable()).thenAnswer((_) async => true);
    when(() => store.queryProductDetails({productId})).thenAnswer(
      (_) async =>
          ProductDetailsResponse(productDetails: [product], notFoundIDs: []),
    );
    when(
      () => store.buyNonConsumable(purchaseParam: any(named: 'purchaseParam')),
    ).thenAnswer((_) async => true);

    final serverReply = Completer<bool>();
    final submittedPurchases = <PurchaseDetails>[];
    var accessRefreshes = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playBillingProvider.overrideWith(
            (ref) => PlayBillingController(
              store: store,
              productIds: {productId},
              userId: () => 'test-user',
              verify: (purchase) {
                submittedPurchases.add(purchase);
                return serverReply.future;
              },
              onVerified: () async => accessRefreshes++,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PlayBillingActions(
              hasActiveSubscription: false,
              canPurchase: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final subscribe = find.widgetWithText(
      FilledButton,
      r'Subscribe · $29.99 / month',
    );
    await tester.tap(subscribe);
    await tester.pumpAndSettle();
    verify(
      () => store.buyNonConsumable(purchaseParam: any(named: 'purchaseParam')),
    ).called(1);

    PurchaseDetails purchase(PurchaseStatus status) => PurchaseDetails(
      productID: productId,
      transactionDate: null,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: 'mock-play-purchase-token',
        source: 'google_play',
      ),
      status: status,
    );
    events.add([purchase(PurchaseStatus.pending)]);
    await tester.pumpAndSettle();
    expect(find.text('Payment pending in Google Play.'), findsOneWidget);
    expect(tester.widget<FilledButton>(subscribe).onPressed, isNull);
    expect(submittedPurchases, isEmpty);

    events.add([purchase(PurchaseStatus.purchased)]);
    await tester.pump();
    expect(submittedPurchases.single.productID, productId);
    expect(
      submittedPurchases.single.verificationData.serverVerificationData,
      'mock-play-purchase-token',
    );
    expect(accessRefreshes, 0);

    serverReply.complete(true);
    await tester.pumpAndSettle();
    expect(accessRefreshes, 1);
    expect(find.text('Subscription verified.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'unverified membership disables purchase even when store is ready',
    (tester) async {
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
                  hasActiveSubscription: false,
                  canPurchase: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final subscribe = find.widgetWithText(
        FilledButton,
        'Subscribe · ₱100 / month',
      );
      expect(tester.widget<FilledButton>(subscribe).onPressed, isNull);
      expect(
        find.textContaining('Verify your current subscription'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Automatically renews until canceled'),
        findsOneWidget,
      );
    },
  );
}
