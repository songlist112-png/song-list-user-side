import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/artist.dart';
import '../../../../shared/models/label.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../application/board_detail_controller.dart';

class MenuBottomSheet extends ConsumerStatefulWidget {
  final bool showArtist;
  final bool showBpm;
  final bool viewMode;
  final bool wideColumns;
  final bool showLabels;
  final List<Artist> artists;
  final List<Label> labels;
  final bool readOnly;
  final Future<bool> Function(bool) onShowArtistChanged;
  final Future<bool> Function(bool) onShowBpmChanged;
  final ValueChanged<bool> onViewModeChanged;
  final ValueChanged<bool> onWideColumnsChanged;
  final ValueChanged<bool> onShowLabelsChanged;
  final VoidCallback onAddArtist;
  final Future<void> Function(String) onRemoveArtist;
  final ValueChanged<Artist> onUpdateArtist;
  final VoidCallback onAddLabel;
  final ValueChanged<Label> onUpdateLabel;
  final Future<void> Function(String) onRemoveLabel;
  final VoidCallback? onExport;
  final VoidCallback? onImport;

  const MenuBottomSheet({
    super.key,
    required this.showArtist,
    required this.showBpm,
    required this.viewMode,
    required this.wideColumns,
    required this.showLabels,
    required this.artists,
    required this.labels,
    this.readOnly = false,
    required this.onShowArtistChanged,
    required this.onShowBpmChanged,
    required this.onViewModeChanged,
    required this.onWideColumnsChanged,
    required this.onShowLabelsChanged,
    required this.onAddArtist,
    required this.onRemoveArtist,
    required this.onUpdateArtist,
    required this.onAddLabel,
    required this.onUpdateLabel,
    required this.onRemoveLabel,
    this.onExport,
    this.onImport,
  });

  @override
  ConsumerState<MenuBottomSheet> createState() => _MenuBottomSheetState();
}

class _MenuBottomSheetState extends ConsumerState<MenuBottomSheet> {
  late bool _showArtist;
  late bool _showBpm;
  late bool _viewMode;
  late bool _wideColumns;
  late bool _showLabels;
  bool _savingDarkMode = false;

  ColorScheme get _colors => Theme.of(context).colorScheme;
  bool get _canManage => !widget.readOnly && !_viewMode;

  @override
  void initState() {
    super.initState();
    _showArtist = widget.showArtist;
    _showBpm = widget.showBpm;
    _viewMode = widget.viewMode;
    _wideColumns = widget.wideColumns;
    _showLabels = widget.showLabels;
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom + 20;
    final isMutating = ref.watch(boardDetailIsMutatingProvider);
    final darkMode = ref.watch(
      settingsProvider.select((settings) => settings.valueOrNull?.darkMode),
    );

    return Scaffold(
      backgroundColor: _colors.surface,
      body: AbsorbPointer(
        absorbing: isMutating,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 8,
              bottom: bottomPadding,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isMutating) ...[
                    const LinearProgressIndicator(minHeight: 2),
                    const SizedBox(height: 12),
                  ],
                  // Header
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Settings',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: _colors.onSurface,
                      ),
                    ),
                  ),
                  // if (widget.readOnly) ...[
                  //   const SizedBox(height: 6),
                  //   Center(
                  //     child: Text(
                  //       'Admin-created board · read only',
                  //       style: TextStyle(
                  //         fontSize: 12,
                  //         color: _colors.onSurfaceVariant,
                  //       ),
                  //     ),
                  //   ),
                  // ],
                  const SizedBox(height: 20),

                  // // Export / Import Section
                  // _buildSection(
                  //   title: 'DATA MANAGEMENT',
                  //   child: Row(
                  //     children: [
                  //       Expanded(
                  //         child: _buildActionButton(
                  //           icon: Icons.upload_outlined,
                  //           label: 'Export',
                  //           onPressed: widget.onExport,
                  //           isPrimary: true,
                  //         ),
                  //       ),
                  //       const SizedBox(width: 12),
                  //       Expanded(
                  //         child: _buildActionButton(
                  //           icon: Icons.download_outlined,
                  //           label: 'Import',
                  //           onPressed: widget.onImport,
                  //           isPrimary: false,
                  //         ),
                  //       ),
                  //     ],
                  //   ),
                  // ),

                  // const SizedBox(height: 24),

                  // Display Settings
                  _buildSection(
                    title: 'DISPLAY SETTINGS',
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _colors.outline.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        children: [
                          _buildSwitchTile(
                            icon: Icons.visibility_outlined,
                            title: 'View Mode',
                            subtitle: 'Hide board editing controls',
                            value: _viewMode,
                            onChanged: _changeViewMode,
                          ),
                          _buildDivider(),
                          _buildSwitchTile(
                            icon: Icons.width_wide_outlined,
                            title: 'Wide Song Columns',
                            subtitle: 'Give lyrics more horizontal space',
                            value: _wideColumns,
                            onChanged: _changeWideColumns,
                          ),
                          _buildDivider(),
                          _buildSwitchTile(
                            icon: Icons.person_outline,
                            title: 'Show Artist',
                            subtitle: 'Display artist names on song cards',
                            value: _showArtist,
                            onChanged: (value) =>
                                unawaited(_changeShowArtist(value)),
                          ),
                          _buildDivider(),
                          _buildSwitchTile(
                            icon: Icons.speed,
                            title: 'Show BPM',
                            subtitle: 'Display tempo on song cards',
                            value: _showBpm,
                            onChanged: (value) =>
                                unawaited(_changeShowBpm(value)),
                          ),
                          _buildDivider(),
                          _buildSwitchTile(
                            icon: Icons.label_outline,
                            title: 'Show Labels',
                            subtitle: 'Display labels on song cards',
                            value: _showLabels,
                            onChanged: _changeShowLabels,
                          ),
                          _buildDivider(),
                          SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            secondary: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.dark_mode_outlined,
                                size: 20,
                                color: AppColors.accent,
                              ),
                            ),
                            title: const Text('Dark Mode'),
                            value: darkMode ?? false,
                            onChanged: darkMode == null || _savingDarkMode
                                ? null
                                : (value) => unawaited(_changeDarkMode(value)),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Artists Section
                  _buildSection(
                    title: 'ARTISTS (${widget.artists.length})',
                    child: Column(
                      children: [
                        if (widget.artists.isEmpty)
                          _buildEmptyState(
                            icon: Icons.person_outline,
                            message: 'No artists added yet',
                          )
                        else
                          ...widget.artists.map(
                            (artist) => _buildListItem(
                              title: artist.name,
                              icon: Icons.person,
                              onEdit: _canManage && artist.canEdit
                                  ? () => widget.onUpdateArtist(artist)
                                  : null,
                              onDelete: _canManage && artist.canEdit
                                  ? () => unawaited(
                                      widget.onRemoveArtist(artist.id),
                                    )
                                  : null,
                            ),
                          ),
                        if (_canManage) ...[
                          const SizedBox(height: 8),
                          _buildAddButton(
                            label: 'Add Artist',
                            icon: Icons.person_add_outlined,
                            onPressed: widget.onAddArtist,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Labels Section
                  _buildSection(
                    title: 'LABELS (${widget.labels.length})',
                    child: Column(
                      children: [
                        if (widget.labels.isEmpty)
                          _buildEmptyState(
                            icon: Icons.label_outline,
                            message: 'No labels added yet',
                          )
                        else
                          ...widget.labels.map(
                            (label) => _buildLabelItem(
                              label: label,
                              onEdit: _canManage && label.canEdit
                                  ? () => widget.onUpdateLabel(label)
                                  : null,
                              onDelete: _canManage && label.canEdit
                                  ? () => unawaited(
                                      widget.onRemoveLabel(label.id),
                                    )
                                  : null,
                            ),
                          ),
                        if (_canManage) ...[
                          const SizedBox(height: 8),
                          _buildAddButton(
                            label: 'Add Label',
                            icon: Icons.add_circle_outline,
                            onPressed: widget.onAddLabel,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _changeShowArtist(bool value) async {
    final previous = _showArtist;
    setState(() => _showArtist = value);
    final didSave = await widget.onShowArtistChanged(value);
    if (!didSave && mounted) setState(() => _showArtist = previous);
  }

  Future<void> _changeShowBpm(bool value) async {
    final previous = _showBpm;
    setState(() => _showBpm = value);
    final didSave = await widget.onShowBpmChanged(value);
    if (!didSave && mounted) setState(() => _showBpm = previous);
  }

  void _changeViewMode(bool value) {
    setState(() => _viewMode = value);
    widget.onViewModeChanged(value);
  }

  void _changeWideColumns(bool value) {
    setState(() => _wideColumns = value);
    widget.onWideColumnsChanged(value);
  }

  void _changeShowLabels(bool value) {
    setState(() => _showLabels = value);
    widget.onShowLabelsChanged(value);
  }

  Future<void> _changeDarkMode(bool value) async {
    if (_savingDarkMode) return;
    setState(() => _savingDarkMode = true);
    try {
      await ref.read(settingsProvider.notifier).updateDarkMode(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save Dark Mode setting.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingDarkMode = false);
    }
  }

  Widget _buildSection({required String title, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _colors.onSurfaceVariant,
              letterSpacing: 0.5,
            ),
          ),
        ),
        child,
      ],
    );
  }

  // Widget _buildActionButton({
  //   required IconData icon,
  //   required String label,
  //   required VoidCallback? onPressed,
  //   required bool isPrimary,
  // }) {
  //   return InkWell(
  //     onTap: onPressed,
  //     borderRadius: BorderRadius.circular(12),
  //     child: Container(
  //       padding: const EdgeInsets.symmetric(vertical: 14),
  //       decoration: BoxDecoration(
  //         color: isPrimary ? AppColors.accent : AppColors.bgCard,
  //         borderRadius: BorderRadius.circular(12),
  //         border: Border.all(
  //           color: isPrimary
  //               ? AppColors.accent
  //               : AppColors.border.withValues(alpha: 0.5),
  //         ),
  //       ),
  //       child: Row(
  //         mainAxisAlignment: MainAxisAlignment.center,
  //         children: [
  //           Icon(
  //             icon,
  //             size: 20,
  //             color: isPrimary ? Colors.white : AppColors.text,
  //           ),
  //           const SizedBox(width: 8),
  //           Text(
  //             label,
  //             style: TextStyle(
  //               fontSize: 15,
  //               fontWeight: FontWeight.w600,
  //               color: isPrimary ? Colors.white : AppColors.text,
  //             ),
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  // }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: AppColors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: _colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.accent.withValues(alpha: 0.5),
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return AppColors.accent;
              }
              return null;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Divider(height: 1, color: _colors.outline.withValues(alpha: 0.3)),
    );
  }

  Widget _buildListItem({
    required String title,
    required IconData icon,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _colors.outline.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  color: _colors.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (onEdit != null) ...[
              IconButton(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                tooltip: 'Edit',
              ),
              IconButton(
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Colors.red,
                ),
                padding: EdgeInsets.zero,
                // constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                tooltip: 'Remove',
              ),
            ] else
              const Tooltip(
                message: 'Admin artist · read only',
                child: Icon(Icons.lock_outline, size: 18),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelItem({
    required Label label,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _colors.outline.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: label.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: label.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label.name,
                style: TextStyle(
                  fontSize: 15,
                  color: _colors.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (label.canEdit) ...[
              IconButton(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: 'Edit',
              ),
              IconButton(
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: Colors.red,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                tooltip: 'Remove',
              ),
            ] else
              const Tooltip(
                message: 'Admin label · read only',
                child: Icon(Icons.lock_outline, size: 18),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.accent.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.accent),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String message}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _colors.outline.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 24,
            color: _colors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: _colors.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
