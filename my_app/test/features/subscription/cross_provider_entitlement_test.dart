// Cross-provider entitlement: a subscription bought on the web (Stripe) or in
// Google Play must unlock the mobile app and must not offer a second purchase.
//
// The fake server returns what `validate_or_start_subscription` returns for
// each case (see supabase/migrations/20261121000000_prefer_active_play_subscription_over_trial.sql
// and web-admin's stripe.ts `toInternalStatus`).
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:my_app/database/local/models/subscription.dart';
import 'package:my_app/features/subscription/data/isar_subscription_repository.dart';
import 'package:my_app/features/subscription/data/subscription_remote_data_source.dart';
import 'package:my_app/features/subscription/presentation/providers/subscription_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _now = DateTime.utc(2026, 12, 16);

Future<SubscriptionGateController> _validate(
  Map<String, Object?> entitlement, {
  Map<String, Object?> playBilling = const {'verified': true, 'active': false},
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode(
        request.uri.path.contains('/functions/') ? playBilling : entitlement,
      ),
    );
    await request.response.close();
  });
  final directory = await Directory.systemTemp.createTemp('cross-provider-');
  final isar = await Isar.open(
    [SubscriptionSchema],
    directory: directory.path,
    name: 'cross_${DateTime.now().microsecondsSinceEpoch}',
  );
  final client = SupabaseClient('http://127.0.0.1:${server.port}', 'test-key');
  final controller = SubscriptionGateController(
    IsarSubscriptionRepository(
      isar,
      SubscriptionRemoteDataSource(client, playProductIds: {'premium'}),
      clock: () => _now,
    ),
    () => 'user-1',
    clock: () => _now,
  );
  addTearDown(() async {
    controller.dispose();
    await client.dispose();
    await server.close(force: true);
    await isar.close(deleteFromDisk: true);
    await directory.delete(recursive: true);
  });
  await controller.validate();
  return controller;
}

Map<String, Object?> _row(String plan, String status) => {
  'plan': plan,
  'status': status,
  'expires_at': _now.add(const Duration(days: 30)).toIso8601String(),
  'last_validated_at': _now.toIso8601String(),
};

void main() {
  setUpAll(_initializeIsarCore);

  group('web (Stripe) subscriber opening the Android app', () {
    test('active Stripe subscription unlocks the app', () async {
      final gate = await _validate(_row('Song List Premium', 'active'));
      expect(gate.state.status, SubscriptionGateStatus.entitled);
    });

    test('active Stripe subscription cannot buy Google Play again', () async {
      final gate = await _validate(_row('Song List Premium', 'active'));
      expect(gate.state.canPurchase, isFalse);
    });

    // Stripe `trialing` is stored as status 'trial' with a paid plan name.
    test('Stripe trialing subscription cannot buy Google Play again', () async {
      final gate = await _validate(_row('Song List Premium', 'trial'));
      expect(gate.state.status, SubscriptionGateStatus.entitled);
      expect(gate.state.canPurchase, isFalse);
    });

    // Stripe `past_due`/`unpaid` is stored as status 'past_due'.
    test(
      'Stripe past_due subscription is understood, not a service error',
      () async {
        final gate = await _validate(_row('Song List Premium', 'past_due'));
        expect(
          gate.state.status,
          isNot(SubscriptionGateStatus.serviceUnavailable),
        );
        expect(gate.state.canPurchase, isFalse);
      },
    );
  });

  group('Google Play subscriber', () {
    test('verified Play subscription unlocks the app', () async {
      final gate = await _validate(
        _row('google_play', 'active'),
        playBilling: {'verified': true, 'active': true},
      );
      expect(gate.state.status, SubscriptionGateStatus.entitled);
      expect(gate.state.canPurchase, isFalse);
    });
  });
}

Future<void> _initializeIsarCore() async {
  final packageConfig = File('.dart_tool/package_config.json');
  final config = jsonDecode(await packageConfig.readAsString());
  final packages = config['packages'] as List<dynamic>;
  final isarFlutterLibs = packages.cast<Map<String, dynamic>>().singleWhere(
    (package) => package['name'] == 'isar_community_flutter_libs',
  );
  final rootUri = isarFlutterLibs['rootUri'] as String;
  final packageRoot = packageConfig.uri.resolve(
    rootUri.endsWith('/') ? rootUri : '$rootUri/',
  );
  final relativeLibraryPath = switch (Abi.current()) {
    Abi.windowsX64 || Abi.windowsArm64 => 'windows/libisar.dll',
    Abi.linuxX64 => 'linux/libisar.so',
    Abi.macosX64 || Abi.macosArm64 => 'macos/libisar.dylib',
    final abi => throw UnsupportedError('Unsupported Isar test ABI: $abi'),
  };
  final library = File.fromUri(packageRoot.resolve(relativeLibraryPath));
  await Isar.initializeIsarCore(libraries: {Abi.current(): library.path});
}
