import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/env.dart';
import '../../data/play_billing_plan.dart';
import 'subscription_provider.dart';

bool get usesPlayBilling =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

final playBillingProvider =
    StateNotifierProvider<PlayBillingController, PlayBillingState>((ref) {
      final client = Supabase.instance.client;
      final controller = PlayBillingController(
        store: InAppPurchase.instance,
        productIds: Env.playSubscriptionProductIds,
        userId: () => client.auth.currentUser?.id,
        verify: (purchase) async {
          final result = await client.functions.invoke(
            'play-billing',
            body: {
              'purchaseToken': purchase.verificationData.serverVerificationData,
              'productId': purchase.productID,
            },
          );
          return result.status == 200 &&
              result.data is Map &&
              result.data['verified'] == true &&
              result.data['active'] == true;
        },
        onVerified: () =>
            ref.read(subscriptionGateProvider.notifier).validate(),
      );
      scheduleMicrotask(() {
        if (controller.mounted) unawaited(controller.recover());
      });
      return controller;
    });

class PlayBillingState {
  const PlayBillingState({
    this.pending = false,
    this.loading = false,
    this.error,
    this.plans = const [],
    this.message,
  });
  final bool pending;
  final bool loading;
  final String? error;
  final String? message;
  final List<PlayBillingPlan> plans;
}

class PlayBillingController extends StateNotifier<PlayBillingState> {
  Future<void> recover() async {
    if (!mounted || userId() == null || productIds.isEmpty) return;
    await restore();
    if (mounted && state.plans.isEmpty && !state.pending) await load();
  }

  PlayBillingController({
    required this.store,
    required this.productIds,
    required this.userId,
    required this.verify,
    required this.onVerified,
  }) : super(const PlayBillingState()) {
    _events = store.purchaseStream.listen(
      (purchases) {
        _queue = _queue.then((_) => _process(purchases));
      },
      onError: (Object _) => _error(
        'Google Play purchase updates unavailable. Please restore purchases.',
      ),
    );
  }
  final InAppPurchase store;
  final Set<String> productIds;
  final String? Function() userId;
  final Future<bool> Function(PurchaseDetails) verify;
  final Future<void> Function() onVerified;
  late final StreamSubscription<List<PurchaseDetails>> _events;
  final Set<String> _completed = {};
  Future<void> _queue = Future.value();

  Future<void> load() async {
    if (state.loading || state.pending) return;
    if (productIds.isEmpty) {
      debugPrint(
        'Play Billing setup pending: PLAY_SUBSCRIPTION_PRODUCT_IDS is empty.',
      );
      _error('Subscriptions are not available yet. Please check back later.');
      return;
    }
    state = PlayBillingState(loading: true, plans: state.plans);
    try {
      if (!await store.isAvailable()) {
        throw StateError('Billing unavailable');
      }
      final response = await store.queryProductDetails(productIds);
      if (response.error != null) throw StateError('Store query failed');
      final plans = response.productDetails
          .map(PlayBillingPlan.fromProduct)
          .whereType<PlayBillingPlan>()
          .toList();
      if (!mounted) return;
      if (plans.isEmpty) throw StateError('No supported plans');
      state = PlayBillingState(plans: plans);
    } catch (_) {
      _error('Subscriptions unavailable. Please try again later.');
    }
  }

  Future<void> buy(PlayBillingPlan plan) async {
    if (state.pending || state.loading || !state.plans.contains(plan)) return;
    final user = userId();
    if (user == null) {
      _error('Sign in before subscribing.');
      return;
    }
    state = PlayBillingState(plans: state.plans, pending: true);
    try {
      final opened = await store.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: plan.product,
          applicationUserName: sha256.convert(utf8.encode(user)).toString(),
        ),
      );
      if (!opened) _error('Could not start Google Play purchase.');
    } catch (_) {
      _error('Could not start Google Play purchase.');
    }
  }

  Future<void> restore() async {
    if (state.loading) return;
    state = PlayBillingState(plans: state.plans, loading: true);
    try {
      await store.restorePurchases();
      await _queue;
      if (mounted && state.error == null && !state.pending) {
        state = PlayBillingState(
          plans: state.plans,
          message: 'Restore checked. Only verified subscriptions grant access.',
        );
      }
    } catch (_) {
      _error('Could not restore purchases. Please try again.');
    }
  }

  Future<void> _process(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (!mounted) return;
      if (!productIds.contains(purchase.productID)) continue;
      if (purchase.status == PurchaseStatus.pending) {
        state = PlayBillingState(
          plans: state.plans,
          pending: true,
          message: 'Payment pending in Google Play.',
        );
        continue;
      }
      if (purchase.status == PurchaseStatus.canceled ||
          purchase.status == PurchaseStatus.error) {
        _error(
          purchase.status == PurchaseStatus.canceled
              ? 'Purchase canceled.'
              : 'Google Play purchase failed.',
        );
        continue;
      }
      final user = userId();
      if (user == null) {
        _error('Sign in to verify your purchase.');
        continue;
      }
      final key = '$user:${purchase.verificationData.serverVerificationData}';
      try {
        if (!_completed.contains(key)) {
          if (!await verify(purchase)) {
            throw StateError('Purchase not verified');
          }
          if (userId() != user || !mounted) return;
          await onVerified();
          _completed.add(key);
        }
        // Server verifies, persists and acknowledges before access is refreshed.
        if (mounted) {
          state = PlayBillingState(
            plans: state.plans,
            message: 'Subscription verified.',
          );
        }
      } catch (_) {
        _error('Purchase not verified. Please retry Restore purchases.');
      }
    }
  }

  void _error(String message) {
    if (mounted) state = PlayBillingState(plans: state.plans, error: message);
  }

  @override
  void dispose() {
    unawaited(_events.cancel());
    super.dispose();
  }
}
