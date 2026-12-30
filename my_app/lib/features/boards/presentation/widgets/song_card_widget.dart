import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/label.dart';
import '../../../../shared/models/song.dart';
import '../../../settings/domain/entities/user_preferences.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../settings/presentation/widgets/text_zoom_control.dart';
import '../../../songs/presentation/widgets/personal_lyrics_text.dart';
import '../../../songs/presentation/widgets/protected_lyrics_text.dart';
import 'attachment_cover.dart';

class SongCardWidget extends StatelessWidget {
  final Song song;
  final bool showArtist;
  final bool showBpm;
  final bool isExpanded;
  final VoidCallback? onTap;
  final Widget? actions;
  final List<Label> availableLabels;
  final AttachmentLoader? onLoadAttachment;

  const SongCardWidget({
    super.key,
    required this.song,
    this.showArtist = true,
    this.showBpm = false,
    this.isExpanded = false,
    this.onTap,
    this.actions,
    this.availableLabels = const [],
    this.onLoadAttachment,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final metaStyle = TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
    final metaItems = [
      if (song.keyDisplay.isNotEmpty)
        _MetaItem(song.keyDisplay, textDirection: TextDirection.ltr),
      if (showArtist && song.artistName?.isNotEmpty == true)
        _MetaItem(song.artistName!),
      if (showBpm && song.tempo != null)
        _MetaItem('${song.tempo} BPM', textDirection: TextDirection.ltr),
    ];
    final labelChips = [
      for (final label in availableLabels)
        if (song.labels.contains(label.id)) _labelChip(label),
    ];
    final hasAttachments = song.attachments.isNotEmpty;
    final loadAttachment = onLoadAttachment;
    final cover = coverAttachment(song.attachments);
    final borderRadius = BorderRadius.circular(10);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: AppColors.shadowCard,
      ),
      child: Material(
        color: colors.surface,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (cover != null && loadAttachment != null)
              AttachmentCover(
                key: ValueKey(cover.id ?? cover.name),
                attachment: cover,
                attachments: song.attachments,
                load: loadAttachment,
              ),
            Semantics(
              expanded: onTap == null ? null : isExpanded,
              child: InkWell(
                onTap: onTap,
                child: Container(
                  constraints: BoxConstraints(
                    minHeight: onTap == null ? 0 : kMinInteractiveDimension,
                  ),
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              song.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          if (onTap != null) ...[
                            const SizedBox(width: 4),
                            Icon(
                              isExpanded
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                          ?actions,
                        ],
                      ),
                      if (song.hasPersonalEdit ||
                          metaItems.isNotEmpty ||
                          hasAttachments) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (song.hasPersonalEdit) ...[
                              const _StatusPill(
                                label: 'Edited',
                                color: AppColors.personalEdit,
                              ),
                              if (metaItems.isNotEmpty || hasAttachments)
                                const SizedBox(width: 10),
                            ],
                            if (metaItems.isNotEmpty)
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    style: metaStyle,
                                    children: _joinMeta(metaItems, metaStyle),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            if (hasAttachments) ...[
                              const SizedBox(width: 8),
                              _AttachmentCount(count: song.attachments.length),
                            ],
                          ],
                        ),
                      ],
                      if (labelChips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 4, runSpacing: 4, children: labelChips),
                      ],
                      if (isExpanded &&
                          song.displayedLyrics?.isNotEmpty == true)
                        _LyricsSection(song: song),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _labelChip(Label label) => Container(
    decoration: BoxDecoration(
      color: label.color,
      borderRadius: BorderRadius.circular(4),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Text(
      label.name,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  List<InlineSpan> _joinMeta(List<_MetaItem> items, TextStyle style) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) {
        spans.add(
          const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: _MetaDot(),
            ),
          ),
        );
      }
      final item = items[i];
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Text(
            item.text,
            maxLines: 1,
            textDirection: item.textDirection,
            style: style,
          ),
        ),
      );
    }
    return spans;
  }
}

class _MetaItem {
  const _MetaItem(this.text, {this.textDirection});

  final String text;
  final TextDirection? textDirection;
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaDot extends StatelessWidget {
  const _MetaDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 3,
    height: 3,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Theme.of(context).colorScheme.outline,
    ),
  );
}

class _AttachmentCount extends StatelessWidget {
  const _AttachmentCount({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.attach_file, size: 13, color: colors.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _LyricsSection extends ConsumerStatefulWidget {
  const _LyricsSection({required this.song});

  final Song song;

  @override
  ConsumerState<_LyricsSection> createState() => _LyricsSectionState();
}

class _LyricsSectionState extends ConsumerState<_LyricsSection> {
  static const _baseSize = 13.0;
  static const _step = 0.2;

  double _currentScale() {
    final preferences = ref.read(settingsProvider).valueOrNull;
    return preferences?.lyricsFontScale ??
        UserPreferences.defaultLyricsFontScale;
  }

  Future<void> _zoomIn() => _setScale(_currentScale() + _step);

  Future<void> _zoomOut() => _setScale(_currentScale() - _step);

  Future<void> _setScale(double value) async {
    if (value == _currentScale()) return;
    try {
      await ref.read(settingsProvider.notifier).updateLyricsFontScale(value);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save text size: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final song = widget.song;
    final hasPersonalEdit = song.hasPersonalEdit;
    final preferences = ref.watch(settingsProvider).valueOrNull;
    final scale =
        preferences?.lyricsFontScale ?? UserPreferences.defaultLyricsFontScale;
    final fontSize = _baseSize * scale;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Divider(color: colors.outline, height: 1),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextZoomControl(
            scale: scale,
            minScale: UserPreferences.minLyricsFontScale,
            maxScale: UserPreferences.maxLyricsFontScale,
            onZoomIn: _zoomIn,
            onZoomOut: _zoomOut,
          ),
        ),
        ProtectedLyricsText(
          child: hasPersonalEdit
              ? PersonalLyricsText(
                  originalLyrics: song.lyrics ?? '',
                  personalLyrics: song.personalLyrics!,
                  fontSize: fontSize,
                )
              : Text(
                  song.lyrics!,
                  style: TextStyle(fontSize: fontSize, height: 1.5),
                ),
        ),
      ],
    );
  }
}
