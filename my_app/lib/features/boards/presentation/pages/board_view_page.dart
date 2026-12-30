import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/artist.dart';
import '../../../../shared/models/label.dart';
import '../../../../shared/models/song.dart';
import '../../../../shared/models/song_column.dart';
import '../../../../shared/models/song_list.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../settings/domain/entities/user_preferences.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../songs/presentation/pages/add_edit_song_page.dart';
import '../../application/board_detail_controller.dart';
import '../../data/board_repository.dart';
import '../../data/last_board_store.dart';
import '../../domain/board_filter.dart';
import '../../domain/song_reorder.dart';
import '../providers/search_history_provider.dart';
import '../widgets/add_column_button.dart';
import '../widgets/key_filter_bar.dart';
import '../widgets/magnetic_column_pager.dart';
import '../widgets/menu_bottom_sheet.dart';
import '../widgets/name_prompt_dialog.dart';
import '../widgets/song_column_widget.dart';

class BoardViewPage extends ConsumerStatefulWidget {
  final String boardId;
  final Future<void> Function()? onExit;
  final Future<void> Function()? onRestoredBoardUnavailable;

  const BoardViewPage({
    super.key,
    required this.boardId,
    this.onExit,
    this.onRestoredBoardUnavailable,
  });

  @override
  ConsumerState<BoardViewPage> createState() => _BoardViewPageState();
}

class _BoardViewPageState extends ConsumerState<BoardViewPage> {
  late SongList _songList;
  bool _isLoading = true;
  Object? _loadError;

  bool get _globalViewMode =>
      ref.read(settingsProvider).valueOrNull?.viewMode ?? false;

  bool get _globalWideSongColumns =>
      ref.read(settingsProvider).valueOrNull?.wideSongColumns ?? false;

  bool get _globalShowLabels =>
      ref.read(settingsProvider).valueOrNull?.showLabels ?? true;

  Widget _buildColumnPage(
    SongColumn column, {
    required bool canManage,
    required bool hasFilters,
  }) {
    final filteredColumn = column.copyWith(
      songs: BoardFilter.songs(
        column.songs,
        key: _activeKey,
        accidental: _activeAccidental,
        retainedSongIds: _expandedSongIds,
      ),
    );
    return SongColumnWidget(
      width: double.infinity,
      column: filteredColumn,
      showArtist: _songList.showArtist,
      showBpm: _songList.showBpm,
      expandedSongIds: _expandedSongIds,
      onSongExpansionToggle: _toggleSongExpansion,
      availableLabels: _globalShowLabels ? _songList.labels : const [],
      onLoadAttachment: _repository.downloadAttachment,
      onAddSong: canManage && !hasFilters
          ? () => _openSongEditor(column.id)
          : null,
      songActions: canManage
          ? (song) =>
                _canManageSong(song) ? _songActions(song, column.id) : null
          : null,
    );
  }

  // Key filter state
  String? _activeKey;
  String? _activeAccidental;

  // View mode state
  final Set<String> _expandedSongIds = <String>{};

  void _toggleSongExpansion(String songId) {
    setState(() {
      if (!_expandedSongIds.add(songId)) {
        _expandedSongIds.remove(songId);
      }
    });
  }

  // Search state
  bool _isSearchMode = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  List<String> _searchSuggestions = [];
  bool _ignoreSearchTextChanges = false;
  Timer? _debounceTimer;
  Timer? _boardReloadDebounce;
  StreamSubscription<void>? _boardSubscription;
  int _initialColumnIndex = 0;

  BoardRepository get _repository => ref.read(boardRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _songList = SongList(
      id: widget.boardId,
      ownerId: '',
      name: '',
      canEdit: false,
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _loadBoard();
    _boardSubscription = _repository.watchChanges().listen((_) {
      _boardReloadDebounce?.cancel();
      _boardReloadDebounce = Timer(const Duration(milliseconds: 120), () {
        if (mounted) {
          unawaited(_loadBoard(showLoading: false));
        }
      });
    });
    _searchController.addListener(_onSearchChanged);
    _searchFocusNode.addListener(() {
      if (!_searchFocusNode.hasFocus) {
        _hideSuggestions();
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _boardReloadDebounce?.cancel();
    _boardSubscription?.cancel();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBoard({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final board = await _repository.fetchBoard(widget.boardId);
      final rememberedColumnIndex = showLoading
          ? await _readRememberedColumnIndex()
          : _initialColumnIndex;
      final lastColumnIndex = board.columns.isEmpty
          ? 0
          : board.columns.length - 1;
      if (mounted) {
        setState(() {
          _songList = board;
          _initialColumnIndex = rememberedColumnIndex.clamp(0, lastColumnIndex);
        });
      }
    } on StateError catch (error) {
      await _handleLoadError(
        error,
        showLoading: showLoading,
        canFallback: true,
      );
    } on Exception catch (error) {
      await _handleLoadError(
        error,
        showLoading: showLoading,
        canFallback: false,
      );
    } finally {
      if (showLoading && mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleLoadError(
    Object error, {
    required bool showLoading,
    required bool canFallback,
  }) async {
    if (showLoading &&
        canFallback &&
        widget.onRestoredBoardUnavailable != null) {
      await widget.onRestoredBoardUnavailable!();
      return;
    }
    if (showLoading) {
      if (mounted) setState(() => _loadError = error);
    } else {
      debugPrint('Silent board refresh failed: $error');
    }
  }

  void _showError(Object error) {
    debugPrint('Board operation failed: $error');
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Could not save change: $error')));
  }

  Future<int> _readRememberedColumnIndex() async {
    try {
      return await ref.read(lastBoardStoreProvider).readColumnIndex();
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not restore board column: $error');
      debugPrintStack(stackTrace: stackTrace);
      return 0;
    }
  }

  Future<void> _rememberColumnIndex(int index) async {
    try {
      await ref.read(lastBoardStoreProvider).saveColumnIndex(index);
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not remember board column: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _onSearchChanged() {
    if (_ignoreSearchTextChanges) return;
    final query = _searchController.text;
    if (!mounted) return;
    setState(() => _searchQuery = query);
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _searchSuggestions = _computeSuggestions(query));
    });
  }

  List<String> _computeSuggestions(String query) {
    final normalized = query.trim().toLowerCase();
    final history = ref.read(searchHistoryProvider);

    if (normalized.isEmpty) {
      return history.take(5).toList();
    }

    final suggestions = <String>[];

    for (final h in history) {
      if (h.toLowerCase().contains(normalized)) {
        suggestions.add(h);
      }
    }

    for (final column in _songList.columns) {
      if (column.title.toLowerCase().contains(normalized) &&
          !suggestions.contains(column.title)) {
        suggestions.add(column.title);
      }
    }

    for (final song in _songList.columns.expand((c) => c.songs)) {
      if (song.title.toLowerCase().contains(normalized) &&
          !suggestions.contains(song.title)) {
        suggestions.add(song.title);
      }
      if (song.artistName != null &&
          song.artistName!.toLowerCase().contains(normalized) &&
          !suggestions.contains(song.artistName!)) {
        suggestions.add(song.artistName!);
      }
    }

    return suggestions.take(8).toList();
  }

  void _onSuggestionSelected(String suggestion) {
    _searchController.text = suggestion;
    _hideSuggestions();
  }

  void _hideSuggestions() {
    _debounceTimer?.cancel();
    if (mounted) setState(() => _searchSuggestions = []);
  }

  Widget _buildSearchSuggestions(BuildContext context) {
    return Material(
      key: const ValueKey('search-suggestions-card'),
      color: const Color(0xE61A2233),
      elevation: 10,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: _searchSuggestions.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          color: Colors.white.withValues(alpha: 0.12),
          indent: 16,
          endIndent: 16,
        ),
        itemBuilder: (context, index) {
          final suggestion = _searchSuggestions[index];
          return ListTile(
            dense: true,
            leading: const Icon(
              Icons.history_rounded,
              size: 18,
              color: Colors.white70,
            ),
            title: Text(
              suggestion,
              style: const TextStyle(fontSize: 15, color: Colors.white),
            ),
            onTap: () => _onSuggestionSelected(suggestion),
          );
        },
      ),
    );
  }

  Widget _buildSearchSuggestionsOverlay(BuildContext context) {
    return Positioned(
      top: 8,
      left: 12,
      right: 12,
      bottom: 8,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: _buildSearchSuggestions(context),
        ),
      ),
    );
  }

  Future<bool> _saveBoard(SongList board) async {
    final previousBoard = _songList;
    setState(() => _songList = board);
    ref.read(boardDetailIsMutatingProvider.notifier).state = true;
    try {
      await _repository.updateBoard(board);
      return true;
    } on Exception catch (error) {
      if (mounted) setState(() => _songList = previousBoard);
      if (mounted) _showError(error);
      return false;
    } finally {
      ref.read(boardDetailIsMutatingProvider.notifier).state = false;
    }
  }

  Future<void> _addColumn() async {
    final name = await showNamePrompt(
      context,
      title: 'Add another column',
      label: 'Column name',
      actionLabel: 'Add',
    );
    if (name == null || !mounted) return;
    await _mutateSongs(() async {
      await _repository.createColumn(
        _songList.id,
        name,
        _songList.columns.length,
      );
    });
  }

  void _openSongEditor(String columnId, {Song? song}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AddEditSongPage(
        existingSong: song,
        availableArtists: _songList.artists
            .map((artist) => artist.name)
            .toSet()
            .toList(),
        availableLabels: _songList.labels,
        onAddArtist: _addArtistFromSongEditor,
        onAddLabel: _showAddLabelDialog,
        onDownloadAttachment: _repository.downloadAttachment,
        onSave: (updatedSong) async {
          if (song == null) {
            final column = _songList.columns.firstWhere(
              (item) => item.id == columnId,
            );
            await _repository.createSong(
              columnId,
              updatedSong,
              column.songs.length,
            );
          } else {
            await _repository.updateSong(updatedSong);
          }
          if (mounted) await _loadBoard(showLoading: false);
        },
        onDelete: song == null
            ? null
            : () async {
                await _repository.deleteSong(song.id);
                if (mounted) await _loadBoard(showLoading: false);
              },
      ),
    );
  }

  bool _canManageSong(Song song) =>
      song.canEdit && song.creatorType == SongCreatorType.user;

  Widget _songActions(Song song, String columnId) {
    final columns = _songList.columns;
    final source = columns.firstWhere((column) => column.id == columnId);
    final songs = source.songs;
    final index = songs.indexWhere((item) => item.id == song.id);
    final canArrange = songs.every(_canManageSong);
    final destinations = columns
        .where(
          (column) =>
              column.id != columnId && column.songs.every(_canManageSong),
        )
        .toList();
    void reorder(int target) => _mutateSongs(
      () => _repository.reorderSongs(reorderSongsByIndex(songs, index, target)),
    );

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Manage ${song.title}',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _openSongEditor(columnId, song: song),
          child: const Text('Edit song'),
        ),
        if (canArrange && index > 0)
          PopupMenuItem(
            value: () => reorder(index - 1),
            child: const Text('Move up'),
          ),
        if (canArrange && index + 1 < songs.length)
          PopupMenuItem(
            value: () => reorder(index + 1),
            child: const Text('Move down'),
          ),
        if (canArrange && destinations.isNotEmpty)
          PopupMenuItem(
            value: () => _moveSong(song, destinations),
            child: const Text('Move to another column'),
          ),
      ],
    );
  }

  Future<void> _moveSong(Song song, List<SongColumn> destinations) async {
    final destination = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Move to another column'),
        children: [
          for (final column in destinations)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, column.id),
              child: Text(column.title),
            ),
        ],
      ),
    );
    if (destination == null || !mounted) return;
    await _mutateSongs(() => _repository.moveSong(song.id, destination));
  }

  Future<void> _mutateSongs(Future<void> Function() mutate) async {
    try {
      await mutate();
      if (mounted) await _loadBoard(showLoading: false);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _setViewMode(bool enabled) {
    if (!mounted || _globalViewMode == enabled) return;
    unawaited(_updateViewMode(enabled));
  }

  void _setWideSongColumns(bool enabled) {
    if (!mounted || _globalWideSongColumns == enabled) return;
    unawaited(_updateWideSongColumns(enabled));
  }

  void _setShowLabels(bool enabled) {
    if (!mounted || _globalShowLabels == enabled) return;
    unawaited(_updateShowLabels(enabled));
  }

  Future<void> _updateViewMode(bool enabled) async {
    try {
      await ref.read(settingsProvider.notifier).updateViewMode(enabled);
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _updateWideSongColumns(bool enabled) async {
    try {
      await ref.read(settingsProvider.notifier).updateWideSongColumns(enabled);
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _updateShowLabels(bool enabled) async {
    try {
      await ref.read(settingsProvider.notifier).updateShowLabels(enabled);
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _removeLabel(String id) async {
    try {
      await _repository.deleteLabel(id);
      if (!mounted) return;
      final labels = _songList.labels.where((label) => label.id != id).toList();
      setState(() => _songList = _songList.copyWith(labels: labels));
      Navigator.pop(context);
      _showMenu();
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _showMenu() async {
    var addLabelRequested = false;
    Label? labelToEdit;
    ModalRoute<dynamic>? menuRoute;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (menuContext) {
        menuRoute ??= ModalRoute.of(menuContext);
        return MenuBottomSheet(
          readOnly: !_songList.canEdit,
          viewMode: _globalViewMode,
          wideColumns: _globalWideSongColumns,
          showLabels: _globalShowLabels,
          showArtist: _songList.showArtist,
          showBpm: _songList.showBpm,
          artists: _songList.artists,
          labels: _songList.labels,
          onViewModeChanged: _setViewMode,
          onWideColumnsChanged: _setWideSongColumns,
          onShowLabelsChanged: _setShowLabels,
          onShowArtistChanged: (val) =>
              _saveBoard(_songList.copyWith(showArtist: val)),
          onShowBpmChanged: (val) =>
              _saveBoard(_songList.copyWith(showBpm: val)),
          onAddArtist: _showArtistDialog,
          onRemoveArtist: _removeArtist,
          onUpdateArtist: _showArtistDialog,
          onAddLabel: () {
            addLabelRequested = true;
            Navigator.of(menuContext).pop();
          },
          onUpdateLabel: (label) {
            labelToEdit = label;
            Navigator.of(menuContext).pop();
          },
          onRemoveLabel: _removeLabel,
          onExport: () {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Export feature coming soon')),
            );
          },
          onImport: () {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Import feature coming soon')),
            );
          },
        );
      },
    );

    if (!addLabelRequested && labelToEdit == null) return;
    await menuRoute?.completed;
    if (!mounted) return;
    await _showAddLabelDialog(existingLabel: labelToEdit);
    if (mounted) unawaited(_showMenu());
  }

  Future<void> _showArtistDialog([Artist? existing]) async {
    Navigator.pop(context);
    final name = await showNamePrompt(
      context,
      title: existing == null ? 'Add Artist' : 'Rename Artist',
      initialValue: existing?.name ?? '',
      label: 'Artist name',
      actionLabel: existing == null ? 'Add' : 'Save',
    );
    if (name == null || name == existing?.name) return;

    try {
      await _saveArtist(name, existing);
      if (!mounted) return;
      _showMenu();
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<String?> _addArtistFromSongEditor() async {
    final name = await showNamePrompt(
      context,
      title: 'Add Artist',
      label: 'Artist name',
      actionLabel: 'Add',
    );
    if (name == null || !mounted) return null;
    for (final artist in _songList.artists) {
      if (artist.name.toLowerCase() == name.toLowerCase()) return artist.name;
    }
    return (await _saveArtist(name)).name;
  }

  Future<Artist> _saveArtist(String name, [Artist? existing]) async {
    final saved = existing == null
        ? await _repository.createArtist(name)
        : await _repository.updateArtist(existing.copyWith(name: name));
    if (!mounted) return saved;
    final artists = existing == null
        ? [..._songList.artists, saved]
        : _songList.artists
              .map((artist) => artist.id == saved.id ? saved : artist)
              .toList();
    setState(() => _songList = _songList.copyWith(artists: artists));
    if (existing == null) AppSnackbar.showSuccess(context, 'Artist created');
    return saved;
  }

  Future<void> _removeArtist(String id) async {
    try {
      await _repository.deleteArtist(id);
      final board = await _repository.fetchBoard(widget.boardId);
      if (!mounted) return;
      setState(() => _songList = board);
      Navigator.pop(context);
      _showMenu();
    } on Exception catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<Label?> _showAddLabelDialog({Label? existingLabel}) async {
    final controller = TextEditingController(text: existingLabel?.name);
    Color selectedColor = existingLabel?.color ?? Colors.blue;
    ModalRoute<dynamic>? dialogRoute;

    final result = await showDialog<Label>(
      context: context,
      builder: (dialogContext) {
        dialogRoute ??= ModalRoute.of(dialogContext);
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final colors = Theme.of(context).colorScheme;
            return Dialog(
              backgroundColor: colors.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Icon
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: selectedColor.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.label_rounded,
                        color: selectedColor,
                        size: 34,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      'Create Label',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      'Create a label to organize your songs.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 24),

                    TextField(
                      controller: controller,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Label name',
                        prefixIcon: const Icon(Icons.edit_outlined),
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: selectedColor,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Choose a color',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children:
                          [
                            Colors.blue,
                            Colors.red,
                            Colors.green,
                            Colors.orange,
                            Colors.purple,
                            Colors.pink,
                            Colors.teal,
                            Colors.amber,
                          ].map((color) {
                            final selected = selectedColor == color;

                            return InkWell(
                              borderRadius: BorderRadius.circular(50),
                              onTap: () {
                                setDialogState(() {
                                  selectedColor = color;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: selected ? 25 : 20,
                                height: selected ? 25 : 20,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? colors.onSurface
                                        : Colors.transparent,
                                    width: 3,
                                  ),
                                  boxShadow: selected
                                      ? [
                                          BoxShadow(
                                            color: color.withValues(alpha: .35),
                                            blurRadius: 10,
                                            spreadRadius: 2,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 20,
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                    ),

                    const SizedBox(height: 32),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: selectedColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () async {
                              final name = controller.text.trim();

                              if (name.isEmpty) return;

                              try {
                                final label = existingLabel == null
                                    ? await _repository.createLabel(
                                        _songList.id,
                                        name,
                                        selectedColor,
                                      )
                                    : await _repository.updateLabel(
                                        _songList.id,
                                        existingLabel.copyWith(
                                          name: name,
                                          color: selectedColor,
                                        ),
                                      );
                                if (!mounted || !dialogContext.mounted) {
                                  return;
                                }
                                Navigator.pop(dialogContext, label);
                              } on Exception catch (error) {
                                if (mounted) _showError(error);
                              }
                            },
                            child: const Text(
                              'Save Label',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    await dialogRoute?.completed;
    controller.dispose();
    if (result != null && mounted) {
      setState(() {
        final labels = existingLabel == null
            ? [..._songList.labels, result]
            : _songList.labels
                  .map((item) => item.id == result.id ? result : item)
                  .toList();
        _songList = _songList.copyWith(labels: labels);
      });
      if (existingLabel == null) {
        AppSnackbar.showSuccess(context, 'Label created');
      }
    }
    return result;
  }

  void _showSearch() => _resetSearch(keepOpen: true);

  void _confirmSearch() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      _hideSuggestions();
      _searchFocusNode.unfocus();
      return;
    }

    unawaited(ref.read(searchHistoryProvider.notifier).addSearch(query));
    _ignoreSearchTextChanges = true;
    try {
      _searchController.clear();
    } finally {
      _ignoreSearchTextChanges = false;
    }
    _debounceTimer?.cancel();
    setState(() {
      _searchQuery = query;
      _searchSuggestions = [];
    });
    _searchFocusNode.unfocus();
  }

  void _submitSearch([String? value]) {
    final query = value ?? _searchController.text;
    unawaited(ref.read(searchHistoryProvider.notifier).addSearch(query));
    _hideSuggestions();
    _searchFocusNode.unfocus();
  }

  void _closeSearch() => _resetSearch(keepOpen: false);

  void _resetSearch({required bool keepOpen}) {
    _searchController.clear();
    _debounceTimer?.cancel();
    if (!keepOpen) _searchFocusNode.unfocus();
    setState(() {
      _isSearchMode = keepOpen;
      _searchQuery = '';
      _searchSuggestions = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    if (_isLoading || settingsState.isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(),
        body: Center(
          child: FilledButton(
            onPressed: _loadBoard,
            child: const Text('Retry loading board'),
          ),
        ),
      );
    }

    final filteredColumns = BoardFilter.columns(
      _songList.columns,
      query: _searchQuery,
      retainedSongIds: _expandedSongIds,
    );
    final matchingColumnId = BoardFilter.firstMatchingColumnId(
      _songList.columns,
      query: _searchQuery,
    );
    final matchingColumnIndex = matchingColumnId == null
        ? null
        : filteredColumns.indexWhere((column) => column.id == matchingColumnId);
    final hasFilters =
        _activeKey != null ||
        _activeAccidental != null ||
        _searchQuery.isNotEmpty;
    final preferences = settingsState.valueOrNull ?? const UserPreferences();
    final canManage =
        _songList.canEdit &&
        _songList.creatorType == BoardCreatorType.user &&
        !preferences.viewMode;
    final viewportFraction = preferences.wideSongColumns
        ? MagneticColumnPager.wideViewportFraction
        : MagneticColumnPager.normalViewportFraction;
    final addColumn = canManage && !_isSearchMode
        ? AddColumnButton(onTap: _addColumn)
        : null;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: IconButton(
          tooltip: _isSearchMode ? 'Cancel search' : 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: _isSearchMode
              ? _closeSearch
              : widget.onExit ?? () => Navigator.of(context).pop(),
        ),
        title: _isSearchMode
            ? TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                cursorColor: const Color.fromARGB(255, 235, 234, 234),
                decoration: const InputDecoration(
                  hintText: 'Search songs and lists...',
                  hintStyle: TextStyle(color: Colors.white70, fontSize: 16),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: true,
                  fillColor: Colors.transparent,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: _submitSearch,
              )
            : Text(_songList.name),
        actions: _isSearchMode
            ? [
                IconButton(
                  tooltip: 'Search songs',
                  icon: const Icon(Icons.search, size: 22),
                  onPressed: _confirmSearch,
                ),
              ]
            : [
                // Search
                IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search, size: 22),
                  onPressed: _showSearch,
                ),
                IconButton(
                  tooltip: 'Board settings',
                  icon: const Icon(Icons.more_vert, size: 22),
                  onPressed: _showMenu,
                ),
              ],
      ),
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Key filter bar - hide when search has no results
                if (filteredColumns.isNotEmpty)
                  KeyFilterBar(
                    activeKey: _activeKey,
                    activeAccidental: _activeAccidental,
                    onKeySelected: (key) {
                      setState(() => _activeKey = key);
                    },
                    onAccidentalSelected: (acc) {
                      setState(() => _activeAccidental = acc);
                    },
                    onClear: () {
                      setState(() {
                        _activeKey = null;
                        _activeAccidental = null;
                      });
                    },
                  ),

                // Columns (horizontal scrolling)
                Expanded(
                  child: filteredColumns.isEmpty
                      ? _searchQuery.isNotEmpty
                            // Search returned no results
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.search_off,
                                      size: 64,
                                      color: Colors.white.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      'No results found',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Try a different search term',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.white.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            // Board is empty
                            : Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.view_column_outlined,
                                      size: 64,
                                      color: Colors.white.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      'No columns yet',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (addColumn != null) ...[
                                      const SizedBox(height: 12),
                                      FractionallySizedBox(
                                        widthFactor: viewportFraction,
                                        child: addColumn,
                                      ),
                                    ],
                                  ],
                                ),
                              )
                      // Board has columns
                      : Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 16),
                          child: MagneticColumnPager(
                            initialPage: _initialColumnIndex,
                            requestedPage: matchingColumnIndex == -1
                                ? null
                                : matchingColumnIndex,
                            viewportFraction: viewportFraction,
                            trailing: addColumn,
                            itemCount: filteredColumns.length,
                            itemBuilder: (_, index) => _buildColumnPage(
                              filteredColumns[index],
                              canManage: canManage,
                              hasFilters: hasFilters,
                            ),
                            onPageChanged: hasFilters
                                ? null
                                : (index) {
                                    if (index < _songList.columns.length) {
                                      unawaited(_rememberColumnIndex(index));
                                    }
                                  },
                          ),
                        ),
                ),
              ],
            ),
            if (_isSearchMode && _searchSuggestions.isNotEmpty)
              _buildSearchSuggestionsOverlay(context),
          ],
        ),
      ),
    );
  }
}
