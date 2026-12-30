import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/song_attachment.dart';
import '../../../../shared/utils/media_type.dart';
import '../pages/attachment_viewer_page.dart';

typedef AttachmentLoader = Future<Uint8List> Function(SongAttachment);

enum AttachmentKind { image, pdf, text, other }

AttachmentKind attachmentKind(SongAttachment attachment) {
  final type = normalizeMediaType(
    attachment.fileType,
    fileName: attachment.name,
  );
  if (type.startsWith('image/')) return AttachmentKind.image;
  return switch (type) {
    'application/pdf' => AttachmentKind.pdf,
    'text/plain' => AttachmentKind.text,
    _ => AttachmentKind.other,
  };
}

bool _hasPicture(SongAttachment attachment) =>
    switch (attachmentKind(attachment)) {
      AttachmentKind.image || AttachmentKind.pdf => true,
      AttachmentKind.text || AttachmentKind.other => false,
    };

/// The first image or PDF, otherwise the first file. Null without attachments.
SongAttachment? coverAttachment(List<SongAttachment> attachments) =>
    attachments.where(_hasPicture).firstOrNull ?? attachments.firstOrNull;

/// Preview at the top of a song card. Tapping it opens the full viewer.
class AttachmentCover extends StatefulWidget {
  const AttachmentCover({
    super.key,
    required this.attachment,
    required this.attachments,
    required this.load,
  });

  final SongAttachment attachment;
  final List<SongAttachment> attachments;
  final AttachmentLoader load;

  @override
  State<AttachmentCover> createState() => _AttachmentCoverState();
}

class _AttachmentCoverState extends State<AttachmentCover> {
  static const _height = 150.0;
  static const _loading = SizedBox(
    height: _height,
    child: Center(
      child: SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );

  // Loaded once: each download updates the board, which rebuilds this card.
  late final Future<Uint8List>? _bytes = _hasPicture(widget.attachment)
      ? widget.load(widget.attachment)
      : null;

  void _open() => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => AttachmentViewerPage(
        attachments: widget.attachments,
        initialIndex: widget.attachments.indexOf(widget.attachment),
        load: widget.load,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'View attachment ${widget.attachment.name}',
      excludeSemantics: true,
      onTap: _open,
      child: Material(
        // The column behind the card is surfaceContainerHighest, so tint instead.
        color: Color.alphaBlend(
          AppColors.accent.withValues(alpha: 0.08),
          colors.surface,
        ),
        shape: Border(bottom: BorderSide(color: colors.outline)),
        child: InkWell(
          onTap: _open,
          child: _bytes == null
              ? _fileRow(colors)
              : FutureBuilder<Uint8List>(
                  future: _bytes,
                  builder: (_, snapshot) {
                    if (snapshot.hasError) return _fileRow(colors);
                    final bytes = snapshot.data;
                    return bytes == null ? _loading : _picture(bytes, colors);
                  },
                ),
        ),
      ),
    );
  }

  Widget _picture(Uint8List bytes, ColorScheme colors) {
    if (attachmentKind(widget.attachment) == AttachmentKind.image) {
      // Always the full width, so wide sheet music keeps its sides.
      return ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: double.infinity,
          minHeight: kMinInteractiveDimension,
          maxHeight: _height,
        ),
        child: Image.memory(
          bytes,
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          cacheWidth: 900,
          errorBuilder: (_, _, _) => _fileRow(colors),
        ),
      );
    }
    return SizedBox(
      height: _height,
      child: IgnorePointer(
        child: PdfDocumentViewBuilder(
          documentRef: PdfDocumentRefData(
            bytes,
            sourceName: widget.attachment.storagePath ?? widget.attachment.name,
          ),
          errorBuilder: (_, _, _) => Center(child: _fileRow(colors)),
          builder: (_, document) {
            if (document == null) return _loading;
            if (document.pages.isEmpty) return Center(child: _fileRow(colors));
            final page = document.pages.first;
            // Fills the card's width and shows the top of page one.
            return LayoutBuilder(
              builder: (_, constraints) => ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: constraints.maxWidth * page.height / page.width,
                  child: PdfPageView(
                    document: document,
                    pageNumber: 1,
                    decoration: const BoxDecoration(color: Colors.white),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _fileRow(ColorScheme colors) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Icon(
            switch (attachmentKind(widget.attachment)) {
              AttachmentKind.image => Icons.image_outlined,
              AttachmentKind.pdf => Icons.picture_as_pdf_outlined,
              AttachmentKind.text ||
              AttachmentKind.other => Icons.description_outlined,
            },
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.attachment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    ),
  );
}
