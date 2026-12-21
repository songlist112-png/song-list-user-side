import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/features/subscription/presentation/providers/play_billing_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/features/subscription/domain/subscription_entitlement.dart';
import 'package:my_app/features/subscription/domain/subscription_repository.dart';
import 'package:my_app/features/subscription/presentation/pages/subscription_plans_page.dart';
import 'package:my_app/features/subscription/presentation/providers/subscription_provider.dart';

class _PlanRepository implements SubscriptionRepository {
  const _PlanRepository(this.entitlement, {this.pendingValidation});

  final SubscriptionEntitlement entitlement;
  final Future<SubscriptionEntitlement>? pendingValidation;

  @override
  Future<SubscriptionEntitlement?> loadCached(String userId) async =>
      entitlement;

  @override
  Future<SubscriptionEntitlement> validate(String userId) =>
      pendingValidation ?? Future.value(entitlement);
}

class _Store extends Mock implements InAppPurchase {}

void main() {
  final now = DateTime(2026, 8, 29, 12);

  SubscriptionEntitlement entitlement({
    required SubscriptionStatus status,
    required String plan,
    DateTime? expiresAt,
  }) => SubscriptionEntitlement(
    plan: plan,
    status: status,
    expiresAt: expiresAt ?? now.add(const Duration(days: 30)),
    lastValidatedAt: now,
    offlineGraceUntil: now.add(const Duration(hours: 24)),
  );

  Future<void> pumpPage(
    WidgetTester tester, {
    required SubscriptionEntitlement entitlement,
    Future<bool> Function(Uri)? launchPortal,
    Future<SubscriptionEntitlement>? pendingValidation,
    Future<bool>? pendingStoreAvailability,
  }) async {
    final store = _Store();
    when(() => store.purchaseStream).thenAnswer((_) => const Stream.empty());
    if (pendingStoreAvailability != null) {
      when(
        () => store.isAvailable(),
      ).thenAnswer((_) => pendingStoreAvailability);
    }
    final controller = SubscriptionGateController(
      _PlanRepository(entitlement, pendingValidation: pendingValidation),
      () => 'user-1',
      clock: () => now,
    );
    if (pendingValidation == null) await controller.validate();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          subscriptionGateProvider.overrideWith((ref) => controller),
          playBillingProvider.overrideWith(
            (ref) => PlayBillingController(
              store: store,
              productIds: pendingStoreAvailability == null ? {} : {'premium'},
              userId: () => 'user-1',
              verify: (_) async => false,
              onVerified: () async {},
            ),
          ),
        ],
        child: MaterialApp(
          home: SubscriptionPlansPage(launchPortal: launchPortal),
        ),
      ),
    );
  }

  testWidgets(
    'replaces Plans & Billing with a centered Cupertino spinner during membership checks',
    (tester) async {
      final active = entitlement(
        status: SubscriptionStatus.active,
        plan: 'monthly',
      );
      final pending = Completer<SubscriptionEntitlement>();
      await pumpPage(
        tester,
        entitlement: active,
        pendingValidation: pending.future,
      );

      final spinner = find.byType(CupertinoActivityIndicator);
      expect(spinner, findsOneWidget);
      expect(
        tester.getCenter(spinner),
        tester.getCenter(find.byType(SubscriptionPlansPage)),
      );
      expect(find.text('Plans & Billing'), findsNothing);
      expect(find.text('Your membership'), findsNothing);

      pending.complete(active);
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoActivityIndicator), findsNothing);
      expect(find.text('Plans & Billing'), findsOneWidget);
      expect(find.text('Subscribed'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'replaces Plans & Billing while Google Play loads',
    (tester) async {
      final storeAvailable = Completer<bool>();
      await pumpPage(
        tester,
        entitlement: entitlement(
          status: SubscriptionStatus.trial,
          plan: 'trial',
        ),
        pendingStoreAvailability: storeAvailable.future,
      );
      await tester.pump();

      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      expect(find.text('Plans & Billing'), findsNothing);
      expect(find.text('Restore purchases'), findsNothing);

      storeAvailable.complete(false);
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoActivityIndicator), findsNothing);
      expect(find.text('Retry Google Play'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'shows active premium subscription as current plan',
    (tester) async {
      await pumpPage(
        tester,
        entitlement: entitlement(
          status: SubscriptionStatus.active,
          plan: 'monthly',
        ),
      );

      expect(find.text('Subscribed'), findsOneWidget);
      expect(find.text('Song List Premium'), findsNWidgets(2));
      expect(find.text('Current plan'), findsOneWidget);
      expect(find.text('Manage subscription'), findsOneWidget);
      expect(find.textContaining('Monthly plan'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets('shows trial expiry in Eastern time and offers premium plans', (
    tester,
  ) async {
    await pumpPage(
      tester,
      entitlement: entitlement(
        status: SubscriptionStatus.trial,
        plan: 'trial',
        expiresAt: DateTime.utc(2026, 9, 28, 2),
      ),
    );

    expect(find.text('Free trial'), findsOneWidget);
    expect(find.text('Song List Trial'), findsOneWidget);
    expect(find.text('Trial ends September 27, 2026 ET'), findsOneWidget);
    expect(find.text('Current plan'), findsNothing);
    expect(find.text('View premium plans'), findsOneWidget);
  }, variant: TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets(
    'opens billing portal from premium card',
    (tester) async {
      Uri? openedUri;
      final portalOpened = Completer<bool>();
      await pumpPage(
        tester,
        entitlement: entitlement(
          status: SubscriptionStatus.active,
          plan: 'monthly',
        ),
        launchPortal: (uri) {
          openedUri = uri;
          return portalOpened.future;
        },
      );

      await tester.tap(find.text('Manage subscription'));
      await tester.pump();

      expect(openedUri, isNotNull);
      expect(openedUri!.scheme, 'https');
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      expect(find.text('Manage subscription'), findsNothing);
      expect(find.text('Plans & Billing'), findsNothing);

      portalOpened.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoActivityIndicator), findsNothing);
      expect(find.text('Manage subscription'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets(
    'premium card remains usable on a narrow screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await pumpPage(
        tester,
        entitlement: entitlement(
          status: SubscriptionStatus.active,
          plan: 'monthly',
        ),
      );

      await tester.scrollUntilVisible(
        find.text('Manage subscription'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Manage subscription'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets('Android uses Play actions and never offers website checkout', (
    tester,
  ) async {
    var portalOpened = false;
    await pumpPage(
      tester,
      entitlement: entitlement(status: SubscriptionStatus.trial, plan: 'trial'),
      launchPortal: (_) async {
        portalOpened = true;
        return true;
      },
    );
    await tester.pumpAndSettle();
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(find.text('Manage Google Play subscriptions'), findsOneWidget);
    expect(find.text('View premium plans'), findsNothing);
    expect(find.textContaining('billing portal'), findsNothing);
    expect(portalOpened, isFalse);
  });
}
