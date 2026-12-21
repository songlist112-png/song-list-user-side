import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../../../core/constants/env.dart';

class SubscriptionRemoteDataSource {
  SubscriptionRemoteDataSource(this._client, {Set<String>? playProductIds})
    : _playProductIds = playProductIds ?? Env.playSubscriptionProductIds;

  final SupabaseClient _client;
  final Set<String> _playProductIds;

  Future<Map<String, dynamic>> validateOrStartTrial() async {
    var billingVerified = true;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        _playProductIds.isNotEmpty) {
      try {
        final result = await _client.functions.invoke(
          'play-billing',
          body: <String, dynamic>{},
        );
        billingVerified =
            result.status == 200 &&
            result.data is Map &&
            result.data['verified'] == true;
      } catch (_) {
        // The RPC only accepts recently server-verified Play access; website access remains independent.
        debugPrint('Play subscription refresh unavailable');
        billingVerified = false;
      }
    }
    final response = await _client.rpc('validate_or_start_subscription');
    if (response is! Map) {
      throw const FormatException('Invalid subscription response');
    }
    return {
      ...Map<String, dynamic>.from(response),
      'billing_verified': billingVerified,
    };
  }
}
