import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/features/subscription/presentation/providers/play_billing_provider.dart';

class _Store extends Mock implements InAppPurchase {}

void main() {
  final product = GooglePlayProductDetails.fromProductDetails(
    const ProductDetailsWrapper(
      description: 'Premium library access',
      name: 'Premium',
      productId: 'premium',
      productType: ProductType.subs,
      title: 'Premium',
      subscriptionOfferDetails: [
        SubscriptionOfferDetailsWrapper(
          basePlanId: 'monthly',
          offerTags: [],
          offerIdToken: 'store-offer',
          pricingPhases: [
            PricingPhaseWrapper(
              billingCycleCount: 0,
              billingPeriod: 'P1M',
              formattedPrice: '₱100',
              priceAmountMicros: 100000000,
              priceCurrencyCode: 'PHP',
              recurrenceMode: RecurrenceMode.infiniteRecurring,
            ),
          ],
        ),
      ],
    ),
  ).single;
  setUpAll(() => registerFallbackValue(PurchaseParam(productDetails: product)));
  late _Store store;
  late StreamController<List<PurchaseDetails>> events;
  late PlayBillingController controller;
  var verifications = 0;
  var unlocks = 0;
  var accepted = true;
  setUp(() {
    store = _Store();
    events = StreamController<List<PurchaseDetails>>(sync: true);
    verifications = 0;
    unlocks = 0;
    accepted = true;
    when(() => store.purchaseStream).thenAnswer((_) => events.stream);
    controller = PlayBillingController(
      store: store,
      productIds: {'premium'},
      userId: () => 'user-1',
      verify: (_) async {
        verifications++;
        return accepted;
      },
      onVerified: () async {
        unlocks++;
      },
    );
  });
  tearDown(() async {
    controller.dispose();
    await events.close();
  });
  PurchaseDetails purchase(PurchaseStatus status) => PurchaseDetails(
    productID: 'premium',
    purchaseID: 'order-1',
    transactionDate: null,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: 'token',
      source: 'google_play',
    ),
    status: status,
  );
  Future<void> send(PurchaseDetails event) async {
    events.add([event]);
    await Future<void>.delayed(Duration.zero);
  }

  test('pending and canceled purchases never verify or grant access', () async {
    await send(purchase(PurchaseStatus.pending));
    expect(controller.state.pending, isTrue);
    await send(purchase(PurchaseStatus.canceled));
    expect(controller.state.pending, isFalse);
    expect(verifications, 0);
    expect(unlocks, 0);
  });
  test(
    'configured product loads real store price and starts account-bound purchase without unlocking',
    () async {
      when(() => store.isAvailable()).thenAnswer((_) async => true);
      when(() => store.queryProductDetails({'premium'})).thenAnswer(
        (_) async =>
            ProductDetailsResponse(productDetails: [product], notFoundIDs: []),
      );
      when(
        () =>
            store.buyNonConsumable(purchaseParam: any(named: 'purchaseParam')),
      ).thenAnswer((_) async => true);
      await controller.load();
      expect(controller.state.error, isNull);
      final plan = controller.state.plans.single;
      expect(plan.product.price, '₱100');
      expect(plan.period, 'month');
      await controller.buy(plan);
      final parameter =
          verify(
                () => store.buyNonConsumable(
                  purchaseParam: captureAny(named: 'purchaseParam'),
                ),
              ).captured.single
              as PurchaseParam;
      expect(parameter.productDetails.id, 'premium');
      expect(
        parameter.applicationUserName,
        sha256.convert(utf8.encode('user-1')).toString(),
      );
      expect(controller.state.pending, isTrue);
      expect(unlocks, 0);
    },
  );
  test(
    'missing product IDs keeps billing pending and never contacts the store',
    () async {
      controller.dispose();
      when(() => store.purchaseStream).thenAnswer((_) => const Stream.empty());
      controller = PlayBillingController(
        store: store,
        productIds: {},
        userId: () => 'user-1',
        verify: (_) async {
          verifications++;
          return true;
        },
        onVerified: () async {
          unlocks++;
        },
      );
      await controller.load();
      expect(controller.state.plans, isEmpty);
      expect(
        controller.state.error,
        'Subscriptions are not available yet. Please check back later.',
      );
      verifyNever(() => store.isAvailable());
      expect(verifications, 0);
      expect(unlocks, 0);
    },
  );
  test('rejected verification never unlocks and remains retryable', () async {
    accepted = false;
    await send(purchase(PurchaseStatus.purchased));
    expect(unlocks, 0);
    expect(controller.state.error, isNotNull);
    accepted = true;
    await send(purchase(PurchaseStatus.restored));
    expect(unlocks, 1);
    expect(verifications, 2);
  });
  test('duplicate events verify once per account and token', () async {
    await send(purchase(PurchaseStatus.purchased));
    await send(purchase(PurchaseStatus.restored));
    expect(verifications, 1);
    expect(unlocks, 1);
  });

  test(
    'startup/resume recovery queries owned purchases and verifies interrupted purchase',
    () async {
      when(() => store.restorePurchases()).thenAnswer((_) async {
        events.add([purchase(PurchaseStatus.restored)]);
      });
      await controller.recover();
      expect(verifications, 1);
      expect(unlocks, 1);
    },
  );
}
