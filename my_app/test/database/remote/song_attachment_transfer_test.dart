import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/database/local/models/sync_queue.dart';
import 'package:my_app/database/remote/datasources/song_remote_datasource.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late Directory directory;
  late HttpServer server;
  late SupabaseClient client;
  late SyncRemoteDataSource remote;
  final requests = <({String method, String path, String body})>[];

  setUp(() async {
    requests.clear();
    directory = await Directory.systemTemp.createTemp('attachments-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bytes = await request.fold<List<int>>([], (all, part) {
        return all..addAll(part);
      });
      requests.add((
        method: request.method,
        path: request.uri.path,
        body: latin1.decode(bytes),
      ));
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        request.uri.path.startsWith('/storage/') ? '{"Key":"stored"}' : '[]',
      );
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    remote = SyncRemoteDataSource(client: client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  SyncQueue songWith(File file, String name) => SyncQueue()
    ..userId = 'user'
    ..entityType = 'songs'
    ..entityId = 'song'
    ..operation = 'upsert'
    ..payload = jsonEncode({
      'id': 'song',
      'created_by': 'user',
      'title': 'Song',
      'attachments': [
        {
          'id': 'file-id',
          'name': name,
          'local_path': file.path,
          'storage_path': null,
          'file_type': 'application/pdf',
          'file_size': 8,
        },
      ],
    });

  test('uploads the document, then records it on the song', () async {
    final file = await File(
      '${directory.path}/chart.pdf',
    ).writeAsString('%PDF-1.7');

    await remote.apply(songWith(file, 'My chart.pdf'));

    final upload = requests.singleWhere(
      (request) => request.path.startsWith('/storage/'),
    );
    expect(
      upload.path,
      '/storage/v1/object/attachments/user/song/file-id__My_chart.pdf',
    );
    expect(upload.body, contains('%PDF-1.7'));
    expect(upload.body, contains('application/pdf'));

    final record = requests.singleWhere(
      (request) =>
          request.path == '/rest/v1/attachments' && request.method == 'POST',
    );
    expect(jsonDecode(record.body), {
      'id': 'file-id',
      'song_id': 'song',
      'file_url': 'user/song/file-id__My_chart.pdf',
      'file_name': 'My chart.pdf',
      'file_type': 'application/pdf',
      'file_size': 8,
      'created_by': 'user',
      'deleted': false,
    });
    expect(requests.indexOf(upload), lessThan(requests.indexOf(record)));
  });

  test('a missing local file fails without recording an attachment', () async {
    await expectLater(
      remote.apply(songWith(File('${directory.path}/gone.pdf'), 'gone.pdf')),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      requests.where(
        (request) =>
            request.path == '/rest/v1/attachments' && request.method == 'POST',
      ),
      isEmpty,
    );
  });

  test('downloads app and web documents from their own buckets', () async {
    await remote.downloadAttachment('user/song/file-id__chart.pdf');
    await remote.downloadAttachment('song/file-id-chart.pdf');

    expect(requests.map((request) => request.path), [
      '/storage/v1/object/attachments/user/song/file-id__chart.pdf',
      '/storage/v1/object/song-attachments/song/file-id-chart.pdf',
    ]);
  });
}
