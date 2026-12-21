import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/core/services/sync_session.dart';
import 'package:my_app/database/local/models/sync_queue.dart';
import 'package:my_app/features/support/sync/support_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  test('keeps captured bearer when the live session refreshes', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var current = _session('A');
    final session = SyncSession(current, () => current);
    final client = session.createClient(
      url: 'http://127.0.0.1:${server.port}',
      key: 'test-anon',
    );
    final received = Completer<String?>();
    final subscription = server.listen((request) async {
      received.complete(request.headers.value(HttpHeaders.authorizationHeader));
      request.response.headers.contentType = ContentType.json;
      request.response.write('[]');
      await request.response.close();
    });
    addTearDown(() async {
      await client.dispose();
      await subscription.cancel();
      await server.close(force: true);
    });
    current = _session('A').copyWith(accessToken: 'refreshed-token-A');
    await client.from('support_tickets').select();
    expect(await received.future, 'Bearer test-token-A');
  });

  test(
    'account switch during upload cannot send queued message as the new account',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final directory = await Directory.systemTemp.createTemp('sync-upload-');
      final file = await File(
        '${directory.path}/test.png',
      ).writeAsBytes([137, 80, 78, 71]);
      var current = _session('A');
      final session = SyncSession(current, () => current);
      final client = session.createClient(
        url: 'http://127.0.0.1:${server.port}',
        key: 'test-anon',
      );
      final uploadStarted = Completer<void>();
      final finishUpload = Completer<void>();
      final authorizations = <String?>[];
      final paths = <String>[];
      final subscription = server.listen((request) async {
        paths.add(request.uri.path);
        authorizations.add(
          request.headers.value(HttpHeaders.authorizationHeader),
        );
        await request.drain<void>();
        uploadStarted.complete();
        await finishUpload.future;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          '{"Key":"support-attachments/A/message__test.png"}',
        );
        await request.response.close();
      });
      addTearDown(() async {
        await client.dispose();
        await subscription.cancel();
        await server.close(force: true);
        await directory.delete(recursive: true);
      });
      final item = SyncQueue()
        ..userId = 'A'
        ..entityType = 'support_messages'
        ..entityId = 'message'
        ..operation = 'upsert'
        ..payload = jsonEncode({
          'id': 'message',
          'ticket_id': 'ticket',
          'body': 'Private account A message',
          'attachment_local_path': file.path,
          'attachment_name': 'test.png',
          'attachment_type': 'image/png',
          'attachment_size': 4,
        });
      final uploading = SupportRemoteDataSource(client: client).apply(item);
      final failure = expectLater(
        uploading,
        throwsA(isA<SyncAccountChanged>()),
      );
      await uploadStarted.future;
      current = _session('B');
      finishUpload.complete();
      await failure;
      expect(paths, hasLength(1));
      expect(paths.single, contains('/storage/v1/object/support-attachments/'));
      expect(authorizations, ['Bearer test-token-A']);
    },
  );
}
