import 'dart:convert';
import 'dart:io';
import 'dart:ffi';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:my_app/database/local/models/subscription.dart';
import 'package:my_app/features/subscription/data/isar_subscription_repository.dart';
import 'package:my_app/features/subscription/data/subscription_remote_data_source.dart';
import 'package:my_app/features/subscription/presentation/providers/subscription_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(_initializeIsarCore);
  var sequence = 0;
  for (final reconciled in [false, true]) {
    for (final status in ['trial', 'expired', 'active']) {
      test(
        'Play reconciliation=$reconciled preserves $status access and controls purchase eligibility',
        () async {
          final now = DateTime.utc(2026, 11, 18);
          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          final requests = <String>[];
          server.listen((request) async {
            requests.add(request.uri.path);
            request.response.headers.contentType = ContentType.json;
            if (request.uri.path.contains('/functions/')) {
              request.response.statusCode = reconciled ? 200 : 503;
              request.response.write(jsonEncode({'verified': reconciled}));
            } else {
              request.response.write(
                jsonEncode({
                  'plan': status == 'trial' ? 'trial' : 'monthly',
                  'status': status,
                  'expires_at': now
                      .add(
                        status == 'expired'
                            ? const Duration(days: -1)
                            : const Duration(days: 10),
                      )
                      .toIso8601String(),
                  'last_validated_at': now.toIso8601String(),
                }),
              );
            }
            await request.response.close();
          });
          final directory = await Directory.systemTemp.createTemp(
            'billing-verification-',
          );
          final isar = await Isar.open(
            [SubscriptionSchema],
            directory: directory.path,
            name: 'billing_${sequence++}',
          );
          final client = SupabaseClient(
            'http://127.0.0.1:${server.port}',
            'test-key',
          );
          final repository = IsarSubscriptionRepository(
            isar,
            SubscriptionRemoteDataSource(client, playProductIds: {'premium'}),
            clock: () => now,
          );
          final controller = SubscriptionGateController(
            repository,
            () => 'user-1',
            clock: () => now,
          );
          addTearDown(() async {
            controller.dispose();
            await client.dispose();
            await server.close(force: true);
            await isar.close(deleteFromDisk: true);
            await directory.delete(recursive: true);
          });
          await controller.validate();
          expect(requests, contains('/functions/v1/play-billing'));
          expect(
            controller.state.status,
            status == 'expired'
                ? SubscriptionGateStatus.expired
                : SubscriptionGateStatus.entitled,
          );
          expect(
            controller.state.canPurchase,
            reconciled && status != 'active',
          );
        },
      );
    }
  }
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
