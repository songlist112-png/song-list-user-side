import 'package:flutter/material.dart';

import '../../../../shared/models/label.dart';
import '../../../../shared/models/song.dart';
import '../../../../shared/models/song_column.dart';
import 'attachment_cover.dart';
import 'song_card_widget.dart';

class SongColumnWidget extends StatefulWidget {
  final SongColumn column;
  final bool showArtist;
  final bool showBpm;
  final List<Label> availableLabels;
  final double? width;
  final Set<String>? expandedSongIds;
  final ValueChanged<String>? onSongExpansionToggle;
  final VoidCallback? onAddSong;
  final Widget? Function(Song)? songActions;
  final AttachmentLoader? onLoadAttachment;

  const SongColumnWidget({
    super.key,
    required this.column,
    this.showArtist = true,
    this.showBpm = false,
    this.availableLabels = const [],
    this.width,
    this.expandedSongIds,
    this.onSongExpansionToggle,
    this.onAddSong,
    this.songActions,
    this.onLoadAttachment,
  }) : assert(
         (expandedSongIds == null) == (onSongExpansionToggle == null),
         'Expanded song IDs and their toggle callback must be provided together.',
       );

  @override
  State<SongColumnWidget> createState() => _SongColumnWidgetState();
}

class _SongColumnWidgetState extends State<SongColumnWidget> {
  final Set<String> _expandedSongIds = {};

  void _toggleSongExpansion(String songId) {
    final onToggle = widget.onSongExpansionToggle;
    if (onToggle != null) {
      onToggle(songId);
    } else {
      setState(() {
        if (!_expandedSongIds.add(songId)) _expandedSongIds.remove(songId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final songs = widget.column.songs;
    final expandedSongIds = widget.expandedSongIds ?? _expandedSongIds;

    return Container(
      width: widget.width ?? MediaQuery.sizeOf(context).width - 32,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListView.builder(
        key: PageStorageKey(widget.column.id),
        primary: false,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: songs.length + (widget.onAddSong == null ? 1 : 2),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 0, 10),
              child: Text(
                widget.column.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
            );
          }
          if (index > songs.length) {
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.onAddSong,
                icon: const Icon(Icons.add),
                label: const Text('Add song'),
              ),
            );
          }
          final song = songs[index - 1];
          return Padding(
            key: ValueKey(song.id),
            padding: const EdgeInsets.only(bottom: 6),
            child: SongCardWidget(
              song: song,
              showArtist: widget.showArtist,
              showBpm: widget.showBpm,
              isExpanded: expandedSongIds.contains(song.id),
              availableLabels: widget.availableLabels,
              actions: widget.songActions?.call(song),
              onLoadAttachment: widget.onLoadAttachment,
              onTap: song.displayedLyrics?.isNotEmpty == true
                  ? () => _toggleSongExpansion(song.id)
                  : null,
            ),
          );
        },
      ),
    );
  }
}
