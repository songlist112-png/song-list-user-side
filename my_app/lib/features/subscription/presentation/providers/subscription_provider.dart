import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../database/isar_database.dart';
import '../../data/isar_subscription_repository.dart';
import '../../data/subscription_remote_data_source.dart';
import '../../domain/subscription_entitlement.dart';
import '../../domain/subscription_repository.dart';

enum SubscriptionGateStatus {
  loading,
  entitled,
  expired,
  internetRequired,
  serviceUnavailable,
}

class SubscriptionGateState {
  const SubscriptionGateState(
    this.status, {
    this.entitlement,
    this.isServerVerified = false,
  });

  const SubscriptionGateState.loading() : this(SubscriptionGateStatus.loading);

  final SubscriptionGateStatus status;
  final SubscriptionEntitlement? entitlement;
  final bool isServerVerified;
  // A Stripe subscription that is trialing or retrying payment still exists on
  // the web, so a Play purchase would charge the user twice.
  bool get canPurchase =>
      isServerVerified &&
      entitlement?.billingVerified == true &&
      entitlement?.status != SubscriptionStatus.pastDue &&
      (status == SubscriptionGateStatus.expired ||
          (status == SubscriptionGateStatus.entitled &&
              entitlement?.isAppTrial == true));
}

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return IsarSubscriptionRepository(
    IsarDatabase.instance,
    SubscriptionRemoteDataSource(Supabase.instance.client),
  );
});

final subscriptionGateProvider =
    StateNotifierProvider.autoDispose<
      SubscriptionGateController,
      SubscriptionGateState
    >((ref) {
      return SubscriptionGateController(
        ref.watch(subscriptionRepositoryProvider),
        () => Supabase.instance.client.auth.currentUser?.id,
      );
    });

class SubscriptionGateController extends StateNotifier<SubscriptionGateState> {
  SubscriptionGateController(
    this._repository,
    this._userId, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(const SubscriptionGateState.loading());

  static const validationTimeout = Duration(seconds: 20);

  final SubscriptionRepository _repository;
  final String? Function() _userId;
  final DateTime Function() _clock;
  Timer? _accessDeadlineTimer;

  Future<void> validate() async {
    _accessDeadlineTimer?.cancel();
    // Loading replaces the whole app, so keep open screens up while re-checking.
    if (state.status != SubscriptionGateStatus.loading &&
        state.status != SubscriptionGateStatus.entitled) {
      state = const SubscriptionGateState.loading();
    }
    final userId = _userId();
    if (userId == null) {
      state = const SubscriptionGateState(
        SubscriptionGateStatus.serviceUnavailable,
      );
      return;
    }

    try {
      final entitlement = await _repository
          .validate(userId)
          .timeout(validationTimeout);
      if (mounted) _setEntitlement(entitlement, serverVerified: true);
    } catch (error) {
      SubscriptionEntitlement? cached;
      try {
        cached = await _repository.loadCached(userId);
      } catch (_) {
        cached = null;
      }
      if (!mounted) return;
      if (cached != null) {
        _setEntitlement(cached);
        if (state.status == SubscriptionGateStatus.entitled ||
            state.status == SubscriptionGateStatus.expired) {
          return;
        }
      }
      state = SubscriptionGateState(
        _isNetworkFailure(error)
            ? SubscriptionGateStatus.internetRequired
            : SubscriptionGateStatus.serviceUnavailable,
      );
    }
  }

  Future<void> validateIfNeeded() {
    if (state.status == SubscriptionGateStatus.loading) {
      return Future<void>.value();
    }
    final entitlement = state.entitlement;
    if (state.status != SubscriptionGateStatus.entitled ||
        entitlement == null ||
        !entitlement.canAccessAt(_clock())) {
      return validate();
    }
    return Future<void>.value();
  }

  void _setEntitlement(
    SubscriptionEntitlement entitlement, {
    bool serverVerified = false,
  }) {
    final now = _clock();
    final status = entitlement.canAccessAt(now)
        ? SubscriptionGateStatus.entitled
        : entitlement.isExpiredAt(now)
        ? SubscriptionGateStatus.expired
        : SubscriptionGateStatus.internetRequired;
    state = SubscriptionGateState(
      status,
      entitlement: entitlement,
      isServerVerified: serverVerified,
    );
    if (status == SubscriptionGateStatus.entitled) {
      _scheduleAccessDeadline(entitlement, now);
    }
  }

  void _scheduleAccessDeadline(
    SubscriptionEntitlement entitlement,
    DateTime now,
  ) {
    final expiration = entitlement.expiresAt;
    final deadline =
        expiration != null && expiration.isBefore(entitlement.offlineGraceUntil)
        ? expiration
        : entitlement.offlineGraceUntil;
    _accessDeadlineTimer?.cancel();
    _accessDeadlineTimer = Timer(deadline.difference(now), () {
      if (mounted) unawaited(validate());
    });
  }

  bool _isNetworkFailure(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is HandshakeException ||
      error is HttpException;

  @override
  void dispose() {
    _accessDeadlineTimer?.cancel();
    super.dispose();
  }
}
