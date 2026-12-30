import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/features/boards/presentation/pages/attachment_viewer_page.dart';
import 'package:my_app/features/boards/presentation/widgets/attachment_cover.dart';
import 'package:my_app/features/boards/presentation/widgets/song_card_widget.dart';
import 'package:my_app/shared/models/song.dart';
import 'package:my_app/shared/models/song_attachment.dart';

const _word = SongAttachment(
  id: 'a',
  name: 'chart.docx',
  storagePath: 'song/chart.docx',
  fileType: 'docx',
  fileSize: 1,
);
const _text = SongAttachment(
  id: 'b',
  name: 'lyrics.txt',
  storagePath: 'song/lyrics.txt',
  fileType: 'text/plain',
  fileSize: 1,
);
const _pdf = SongAttachment(
  id: 'c',
  name: 'lyrics.pdf',
  storagePath: 'song/lyrics.pdf',
  fileType: 'application/pdf',
  fileSize: 1,
);
const _image = SongAttachment(
  id: 'd',
  name: 'lyrics.png',
  storagePath: 'song/lyrics.png',
  fileType: 'image/png',
  fileSize: 1,
);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Widget _card(List<SongAttachment> attachments, AttachmentLoader load) =>
    MaterialApp(
      home: Scaffold(
        body: SongCardWidget(
          song: Song(id: 'song', title: 'Song', attachments: attachments),
          onLoadAttachment: load,
        ),
      ),
    );

void main() {
  test('cover is the first image or PDF, then the first file', () {
    expect(coverAttachment(const [_word, _pdf, _image]), _pdf);
    expect(coverAttachment(const [_word, _text]), _word);
    expect(coverAttachment(const []), isNull);
  });

  testWidgets('song without lyrics opens its image, loaded once', (
    tester,
  ) async {
    var loads = 0;
    Future<Uint8List> load(SongAttachment _) async {
      loads++;
      return _png;
    }

    await tester.pumpWidget(_card(const [_image], load));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(_card(const [_image], load));
    await tester.pump();
    expect(loads, 1);

    await tester.tap(find.byType(AttachmentCover));
    await tester.pumpAndSettle();
    expect(find.byType(AttachmentViewerPage), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('viewer steps between files and shows text and fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      _card(const [_word, _text], (_) async => utf8.encode('Verse one')),
    );
    await tester.tap(find.byType(AttachmentCover));
    await tester.pumpAndSettle();
    expect(
      find.text('This file type has no preview in the app.'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Next attachment'));
    await tester.pumpAndSettle();
    expect(find.text('Verse one'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
  });

  testWidgets('failed download falls back to the file name and can retry', (
    tester,
  ) async {
    var online = false;
    await tester.pumpWidget(
      _card(const [_image], (_) async {
        if (!online) throw const FileSystemException('offline');
        return _png;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('lyrics.png'), findsOneWidget);

    await tester.tap(find.byType(AttachmentCover));
    await tester.pumpAndSettle();
    online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
