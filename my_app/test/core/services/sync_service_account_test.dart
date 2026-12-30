import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mocktail/mocktail.dart';
import 'package:my_app/core/services/sync_service.dart';
import 'package:my_app/database/local/models/cached_board.dart';
import 'package:my_app/database/local/models/profile.dart';
import 'package:my_app/database/local/models/personal_song_edit.dart';
import 'package:my_app/database/local/models/sync_metadata.dart';
import 'package:my_app/database/local/models/sync_queue.dart';
import 'package:my_app/database/remote/datasources/profile_remote_datasource.dart';
import 'package:my_app/database/remote/datasources/song_remote_datasource.dart';
import 'package:my_app/database/remote/models/sync_pull_models.dart';
import 'package:my_app/features/settings/data/settings_sync_coordinator.dart';
import 'package:my_app/features/support/sync/support_sync_coordinator.dart';
import 'package:my_app/shared/models/song_attachment.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Remote extends Mock implements SyncRemoteDataSource {}

class _ProfileRemote extends Mock implements ProfileRemoteDataSource {}

class _Support extends Mock implements SupportSyncCoordinator {}

class _Settings extends Mock implements SettingsSyncCoordinator {}

class _Connectivity extends Mock implements Connectivity {}

Session _session(String id) => Session(
  accessToken: 'test-token-$id',
  tokenType: 'bearer',
  user: User(
    id: id,
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  ),
);

void main() {
  late Directory directory;
  late Isar isar;
  setUpAll(() async {
    registerFallbackValue(SyncQueue());
    await _initializeIsarCore();
  });
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sync-account-');
    isar = await Isar.open(
      [
        CachedBoardSchema,
        SyncQueueSchema,
        SyncMetadataSchema,
        ProfileSchema,
        PersonalSongEditRecordSchema,
      ],
      directory: directory.path,
      name: 'sync_${DateTime.now().microsecondsSinceEpoch}',
    );
  });
  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await directory.delete(recursive: true);
  });

  test('file downloads finish instead of waiting on themselves', () async {
    final service = SyncService(
      isar: isar,
      remote: _Remote(),
      connectivity: _Connectivity(),
      currentSession: () => null,
    );
    final avatar = File('${directory.path}/avatar.png');
    await avatar.writeAsBytes([1]);
    final profile = Profile()
      ..userId = 'A'
      ..avatarUrl = 'https://example.test/avatar.png'
      ..avatarLocalPath = avatar.path;
    expect(
      await service
          .cacheProfileAvatar(profile)
          .timeout(const Duration(seconds: 2)),
      avatar.path,
    );

    // No path plugin in tests, so this must fail, not hang.
    await expectLater(
      service
          .downloadAttachment(
            const SongAttachment(
              id: 'a',
              name: 'lyrics.png',
              storagePath: 'song/lyrics.png',
              fileType: 'image/png',
              fileSize: 1,
            ),
          )
          .timeout(const Duration(seconds: 2)),
      throwsA(isNot(isA<TimeoutException>())),
    );
  });

  for (final switchesAccount in [false, true]) {
    test(
      switchesAccount
          ? 'discards delayed structure after account A changes to B'
          : 'uploads owned song writes for the active non-admin account',
      () async {
        var session = _session('A');
        final remote = _Remote();
        final profiles = _ProfileRemote();
        final support = _Support();
        final settings = _Settings();
        final connectivity = _Connectivity();
        final requested = Completer<void>();
        final response = Completer<SyncStructureDelta>();
        final now = DateTime.utc(2026, 11, 18);
        final ownSong = SyncQueue()
          ..userId = 'A'
          ..entityType = 'songs'
          ..entityId = 'song'
          ..operation = 'upsert'
          ..payload = '{"created_by":"A","title":"Offline draft"}'
          ..status = 'pending'
          ..createdAt = now;
        await isar.writeTxn(() => isar.syncQueues.put(ownSong));
        when(
          () => connectivity.checkConnectivity(),
        ).thenAnswer((_) async => [ConnectivityResult.wifi]);
        when(() => remote.serverTime()).thenAnswer((_) async => now);
        when(
          () => remote.hasChangesSince(any()),
        ).thenAnswer((_) async => false);
        when(() => remote.apply(any())).thenAnswer((_) async {});
        when(() => support.handles(any())).thenReturn(false);
        when(() => settings.handles(any())).thenReturn(false);
        when(() => profiles.fetchCurrent('A')).thenAnswer((_) async => null);
        when(
          () => remote.fetchPersonalSongEdits(since: any(named: 'since')),
        ).thenAnswer((_) async => []);
        when(() => support.pull('A')).thenAnswer((_) async {});
        when(() => settings.pull('A')).thenAnswer((_) async {});
        when(
          () => remote.fetchStructureDelta(
            since: any(named: 'since'),
            until: now,
          ),
        ).thenAnswer((_) {
          requested.complete();
          return response.future;
        });
        when(
          () => remote.fetchVisibleSongCount(until: now),
        ).thenAnswer((_) async => 0);
        when(
          () => remote.fetchSongPage(
            until: now,
            pageSize: 500,
            since: any(named: 'since'),
            cursorUpdatedAt: any(named: 'cursorUpdatedAt'),
            cursorId: any(named: 'cursorId'),
          ),
        ).thenAnswer(
          (_) async => SyncSongPage.fromJson({
            'rows': [],
            'has_more': false,
          }, pageSize: 500),
        );
        final service = SyncService(
          isar: isar,
          remote: remote,
          profileRemote: profiles,
          supportSync: support,
          settingsSync: settings,
          connectivity: connectivity,
          currentSession: () => session,
        );
        final followup = switchesAccount
            ? null
            : service.statusChanges
                  .where((status) => status.phase == SyncPhase.completed)
                  .take(2)
                  .last;
        final syncing = service.synchronize();
        await requested.future;
        if (switchesAccount) session = _session('B');
        response.complete(
          SyncStructureDelta(
            currentUserIsAdmin: false,
            boards: [
              {
                'id': 'private-board',
                'name': 'Private content',
                'created_by': 'B',
                'created_at': now.toIso8601String(),
                'updated_at': now.toIso8601String(),
                'deleted': false,
              },
            ],
            columns: [],
            labels: [],
            artists: [],
            tombstones: [],
          ),
        );
        await syncing;
        await followup;
        expect(await isar.cachedBoards.count(), switchesAccount ? 0 : 1);
        final queued = await isar.syncQueues.get(ownSong.id);
        if (switchesAccount) {
          expect(queued?.status, 'pending');
          expect(queued?.payload, ownSong.payload);
          verifyNever(() => remote.apply(any()));
        } else {
          expect(queued, isNull);
          verify(() => remote.apply(any())).called(1);
        }

        expect(
          (await isar.syncMetadatas.where().findFirst())?.initialSyncComplete,
          !switchesAccount,
        );
        if (switchesAccount) {
          verifyNever(() => remote.fetchVisibleSongCount(until: now));
        }
        await service.stop();
      },
    );
  }

  test(
    'keeps queued writes pending when account changes during upload',
    () async {
      var session = _session('A');
      final remote = _Remote();
      final profiles = _ProfileRemote();
      final support = _Support();
      final settings = _Settings();
      final connectivity = _Connectivity();
      final started = Completer<void>();
      final uploaded = Completer<void>();
      final now = DateTime.utc(2026, 11, 18);
      final item = SyncQueue()
        ..userId = 'A'
        ..entityType = 'support_messages'
        ..entityId = 'message'
        ..operation = 'upsert'
        ..payload = '{"body":"Private A message"}'
        ..status = 'pending'
        ..createdAt = now;
      await isar.writeTxn(() => isar.syncQueues.put(item));
      when(
        () => connectivity.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.wifi]);
      when(() => remote.serverTime()).thenAnswer((_) async => now);
      when(() => profiles.fetchCurrent('A')).thenAnswer((_) async => null);
      when(
        () => remote.fetchPersonalSongEdits(since: any(named: 'since')),
      ).thenAnswer((_) async => []);
      when(() => support.pull('A')).thenAnswer((_) async {});
      when(() => settings.pull('A')).thenAnswer((_) async {});
      when(
        () => remote.fetchStructureDelta(
          since: any(named: 'since'),
          until: now,
        ),
      ).thenAnswer(
        (_) async => SyncStructureDelta(
          currentUserIsAdmin: false,
          boards: [],
          columns: [],
          labels: [],
          artists: [],
          tombstones: [],
        ),
      );
      when(
        () => remote.fetchVisibleSongCount(until: now),
      ).thenAnswer((_) async => 0);
      when(
        () => remote.fetchSongPage(
          until: now,
          pageSize: 500,
          since: any(named: 'since'),
          cursorUpdatedAt: any(named: 'cursorUpdatedAt'),
          cursorId: any(named: 'cursorId'),
        ),
      ).thenAnswer(
        (_) async => SyncSongPage.fromJson({'rows': []}, pageSize: 500),
      );
      when(() => support.handles(any())).thenReturn(true);
      when(() => support.apply(any())).thenAnswer((_) {
        started.complete();
        return uploaded.future;
      });
      final service = SyncService(
        isar: isar,
        remote: remote,
        profileRemote: profiles,
        supportSync: support,
        settingsSync: settings,
        connectivity: connectivity,
        currentSession: () => session,
      );
      final syncing = service.synchronize();
      await started.future;
      session = _session('B');
      uploaded.complete();
      await syncing;
      final queued = await isar.syncQueues.get(item.id);
      expect(queued?.userId, 'A');
      expect(queued?.status, 'pending');
      expect(queued?.attempts, 0);
      expect(queued?.lastError, isNull);
      await service.stop();
    },
  );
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
