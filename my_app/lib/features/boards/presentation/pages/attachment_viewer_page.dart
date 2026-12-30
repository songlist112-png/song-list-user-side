import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../shared/models/song_attachment.dart';
import '../../../songs/presentation/widgets/protected_lyrics_text.dart';
import '../widgets/attachment_cover.dart';

/// Shows a song's files inside the app, where lyrics stay copy-protected.
class AttachmentViewerPage extends StatefulWidget {
  const AttachmentViewerPage({
    super.key,
    required this.attachments,
    required this.initialIndex,
    required this.load,
  });

  final List<SongAttachment> attachments;
  final int initialIndex;
  final AttachmentLoader load;

  @override
  State<AttachmentViewerPage> createState() => _AttachmentViewerPageState();
}

class _AttachmentViewerPageState extends State<AttachmentViewerPage> {
  late int _index = widget.initialIndex;
  late Future<Uint8List> _bytes = _load();

  SongAttachment get _attachment => widget.attachments[_index];

  Future<Uint8List> _load() => widget.load(_attachment);

  void _show(int index) => setState(() {
    _index = index;
    _bytes = _load();
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = widget.attachments.length;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(_attachment.name, style: const TextStyle(fontSize: 16)),
        actions: [
          if (count > 1) ...[
            IconButton(
              tooltip: 'Previous attachment',
              onPressed: _index == 0 ? null : () => _show(_index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${_index + 1} of $count'),
            IconButton(
              tooltip: 'Next attachment',
              onPressed: _index == count - 1 ? null : () => _show(_index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        child: attachmentKind(_attachment) == AttachmentKind.other
            ? const _Message('This file type has no preview in the app.')
            : FutureBuilder<Uint8List>(
                key: ValueKey(_index),
                future: _bytes,
                builder: (_, snapshot) {
                  if (snapshot.hasError) return _loadError();
                  final bytes = snapshot.data;
                  if (bytes == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _content(bytes);
                },
              ),
      ),
    );
  }

  Widget _loadError() => _Message(
    'Could not load this file. Check your connection and try again.',
    action: FilledButton(
      onPressed: () => _show(_index),
      child: const Text('Try again'),
    ),
  );

  Widget _content(Uint8List bytes) => switch (attachmentKind(_attachment)) {
    AttachmentKind.image => InteractiveViewer(
      maxScale: 5,
      child: SizedBox.expand(
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          semanticLabel: _attachment.name,
          errorBuilder: (_, _, _) =>
              const _Message('This image could not be shown.'),
        ),
      ),
    ),
    AttachmentKind.pdf => PdfViewer.data(
      bytes,
      sourceName: _attachment.storagePath ?? _attachment.name,
      params: PdfViewerParams(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        textSelectionParams: const PdfTextSelectionParams(enabled: false),
      ),
    ),
    AttachmentKind.text => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ProtectedLyricsText(
        child: Text(
          utf8.decode(bytes, allowMalformed: true),
          style: const TextStyle(fontSize: 16, height: 1.5),
        ),
      ),
    ),
    AttachmentKind.other => const SizedBox.shrink(),
  };
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}
