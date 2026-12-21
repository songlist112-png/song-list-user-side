import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/label.dart';
import '../../../../shared/models/song.dart';
import '../../../../shared/models/song_attachment.dart';
import '../../../../shared/utils/media_type.dart';

enum _AttachmentAction { view, download, remove }

class AddEditSongPage extends StatefulWidget {
  final Song? existingSong;
  final List<String> availableArtists;
  final List<Label> availableLabels;
  final Future<void> Function(Song) onSave;
  final Future<void> Function()? onDelete;
  final Future<String?> Function()? onAddArtist;
  final Future<Label?> Function()? onAddLabel;
  final Future<Uint8List> Function(SongAttachment)? onDownloadAttachment;
  final Future<void> Function(String path, String mediaType)? onOpenAttachment;

  const AddEditSongPage({
    super.key,
    this.existingSong,
    required this.availableArtists,
    this.availableLabels = const [],
    required this.onSave,
    this.onDelete,
    this.onAddArtist,
    this.onAddLabel,
    this.onDownloadAttachment,
    this.onOpenAttachment,
  });

  @override
  State<AddEditSongPage> createState() => _AddEditSongPageState();
}

class _AddEditSongPageState extends State<AddEditSongPage> {
  ColorScheme get _colors => Theme.of(context).colorScheme;

  late final TextEditingController _titleController;
  late final TextEditingController _tempoController;
  late final TextEditingController _lyricsController;
  String? _selectedArtist;
  late final List<String> _availableArtists;
  late final List<Label> _availableLabels;
  String? _selectedKey;
  String _selectedKeyType = 'Major';
  List<SongAttachment> _attachments = [];
  List<String> _selectedLabelIds = [];
  bool _isAddingArtist = false;
  bool _isAddingLabel = false;
  static const List<String> _keys = [
    '(none)',
    "C",
    "C♯",
    "D",
    "Db",
    "D#",
    "E♭",
    "E",
    "F",
    "F♯",
    "G",
    "Gb",
    "G#",
    "A♭",
    "A",
    "A#",
    "B♭",
    "B",
  ];
  static const List<String> _keyTypes = ["Major", "Minor", "Freygish"];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.existingSong?.title ?? '',
    );
    _tempoController = TextEditingController(
      text: widget.existingSong?.tempo?.toString() ?? '',
    );
    _lyricsController = TextEditingController(
      text: widget.existingSong?.lyrics ?? '',
    );
    _selectedArtist = widget.existingSong?.artistName;
    _availableArtists = [...widget.availableArtists];
    _availableLabels = [...widget.availableLabels];
    if (_selectedArtist case final artist?
        when !_availableArtists.contains(artist)) {
      _availableArtists.add(artist);
    }
    _selectedKey = widget.existingSong?.key;
    _selectedKeyType = widget.existingSong?.keyType ?? 'Major';
    _attachments = List<SongAttachment>.from(
      widget.existingSong?.attachments ?? const [],
    );
    _selectedLabelIds = List<String>.from(widget.existingSong?.labels ?? []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _tempoController.dispose();
    _lyricsController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_titleController.text.trim().isEmpty || _isSaving) return;

    final song = Song(
      id:
          widget.existingSong?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      createdBy: widget.existingSong?.createdBy,
      creatorType: widget.existingSong?.creatorType ?? SongCreatorType.user,
      canEdit: widget.existingSong?.canEdit ?? true,
      title: _titleController.text.trim(),
      artistName: _selectedArtist,
      tempo: int.tryParse(_tempoController.text),
      key: _selectedKey == '(none)' ? null : _selectedKey,
      keyType: _selectedKeyType,
      lyrics: _lyricsController.text.isNotEmpty ? _lyricsController.text : null,
      attachments: _attachments,
      labels: _selectedLabelIds,
    );
    setState(() => _isSaving = true);
    try {
      await widget.onSave(song);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleDelete() async {
    if (widget.onDelete == null || _isSaving) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete song?'),
        content: Text(
          'Delete "${widget.existingSong?.title ?? _titleController.text}" from this board?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.onDelete!();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) _showError(error, action: 'delete song');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleAddArtist() async {
    final addArtist = widget.onAddArtist;
    if (addArtist == null || _isAddingArtist) return;
    setState(() => _isAddingArtist = true);
    try {
      final artist = await addArtist();
      if (!mounted || artist == null) return;
      setState(() {
        if (!_availableArtists.contains(artist)) {
          _availableArtists.add(artist);
        }
        _selectedArtist = artist;
      });
    } on Exception catch (error) {
      if (mounted) _showError(error, action: 'create artist');
    } finally {
      if (mounted) setState(() => _isAddingArtist = false);
    }
  }

  Future<void> _handleAddLabel() async {
    final addLabel = widget.onAddLabel;
    if (addLabel == null || _isAddingLabel) return;
    setState(() => _isAddingLabel = true);
    try {
      final label = await addLabel();
      if (!mounted || label == null) return;
      setState(() {
        if (!_availableLabels.any((item) => item.id == label.id)) {
          _availableLabels.add(label);
        }
        if (!_selectedLabelIds.contains(label.id)) {
          _selectedLabelIds.add(label.id);
        }
      });
    } on Exception catch (error) {
      if (mounted) _showError(error, action: 'create label');
    } finally {
      if (mounted) setState(() => _isAddingLabel = false);
    }
  }

  void _showError(Object error, {String action = 'save song'}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Could not $action: $error')));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingSong != null;

    return Scaffold(
      backgroundColor: _colors.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: _colors.onSurface,
        elevation: 0,
        title: Text(
          isEditing ? 'Edit Song' : 'New Song',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _colors.onSurface,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.close, color: _colors.onSurface, size: 24),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (widget.onDelete != null)
            IconButton(
              onPressed: _isSaving ? null : _handleDelete,
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              tooltip: 'Delete song',
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _isSaving ? null : _handleSave,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: const Text(
                'Save',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Basic Information Section
            _buildSection(
              title: 'BASIC INFORMATION',
              children: [
                // Title
                _buildTextField(
                  label: 'Title',
                  controller: _titleController,
                  hintText: 'Enter song title',
                  isRequired: true,
                ),
                const SizedBox(height: 16),

                // Artist
                _buildFieldLabel('Artist'),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: _colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _colors.outline.withValues(alpha: 0.5),
                          ),
                        ),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(_selectedArtist),
                          initialValue: _selectedArtist,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            border: InputBorder.none,
                            hintText: 'Select artist',
                          ),
                          dropdownColor: _colors.surface,
                          items: _availableArtists.map((a) {
                            return DropdownMenuItem(
                              value: a,
                              child: Text(
                                a,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: _colors.onSurface,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() => _selectedArtist = val);
                          },
                        ),
                      ),
                    ),
                    if (widget.onAddArtist != null) ...[
                      const SizedBox(width: 10),
                      Container(
                        height: 48,
                        width: 48,
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: IconButton(
                          onPressed: _isAddingArtist ? null : _handleAddArtist,
                          icon: _isAddingArtist
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add, size: 20),
                          color: AppColors.accent,
                          tooltip: 'Add new artist',
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Musical Details Section
            _buildSection(
              title: 'MUSICAL DETAILS',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        label: 'Tempo (BPM)',
                        controller: _tempoController,
                        hintText: '120',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Key
                _buildFieldLabel('Key'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Container(
                        decoration: BoxDecoration(
                          color: _colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _colors.outline.withValues(alpha: 0.5),
                          ),
                        ),
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedKey ?? '(none)',
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            border: InputBorder.none,
                          ),
                          dropdownColor: _colors.surface,
                          items: _keys.map((k) {
                            return DropdownMenuItem(
                              value: k,
                              child: Text(
                                k,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: _colors.onSurface,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() => _selectedKey = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: Container(
                        decoration: BoxDecoration(
                          color: _colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _colors.outline.withValues(alpha: 0.5),
                          ),
                        ),
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedKeyType,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            border: InputBorder.none,
                          ),
                          dropdownColor: _colors.surface,
                          items: _keyTypes.map((t) {
                            return DropdownMenuItem(
                              value: t,
                              child: Text(
                                t,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: _colors.onSurface,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() => _selectedKeyType = val ?? 'Major');
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Labels Section
            _buildLabelsSection(),

            const SizedBox(height: 24),

            // Lyrics Section
            _buildSection(
              title: 'LYRICS / NOTES',
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: _colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _colors.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  child: TextField(
                    controller: _lyricsController,
                    maxLines: 6,
                    style: TextStyle(
                      fontSize: 15,
                      color: _colors.onSurface,
                      height: 1.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter lyrics or notes...',
                      hintStyle: TextStyle(
                        color: _colors.onSurfaceVariant,
                        fontSize: 15,
                      ),
                      contentPadding: EdgeInsets.all(16),
                      border: InputBorder.none,
                      alignLabelWithHint: true,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Attachments Section
            _buildSection(
              title: 'ATTACHMENTS',
              children: [
                InkWell(
                  onTap: _pickFile,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.3),
                        width: 1.5,
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.add_circle_outline,
                          size: 20,
                          color: AppColors.accent,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Add attachment',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Display attached files
                if (_attachments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ..._attachments.asMap().entries.map((entry) {
                    final index = entry.key;
                    final attachment = entry.value;
                    final fileName = attachment.name;
                    final extension = fileName.toLowerCase().split('.').last;

                    // Determine icon and color based on file type
                    IconData fileIcon;
                    Color fileColor;

                    if (extension == 'pdf') {
                      fileIcon = Icons.picture_as_pdf;
                      fileColor = Colors.red;
                    } else if (['jpg', 'jpeg', 'png'].contains(extension)) {
                      fileIcon = Icons.image;
                      fileColor = Colors.blue;
                    } else if (['doc', 'docx'].contains(extension)) {
                      fileIcon = Icons.description;
                      fileColor = Colors.indigo;
                    } else if (extension == 'txt') {
                      fileIcon = Icons.text_snippet;
                      fileColor = Colors.grey;
                    } else {
                      fileIcon = Icons.insert_drive_file;
                      fileColor = AppColors.accent;
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _colors.outline.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: fileColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(fileIcon, size: 20, color: fileColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                fileName,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: _colors.onSurface,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.more_vert, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              tooltip: 'Attachment actions',
                              onPressed: () => _showAttachmentActions(
                                attachment,
                                index,
                                canDownload:
                                    isEditing &&
                                    attachment.storagePath != null &&
                                    widget.onDownloadAttachment != null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required List<Widget> children,
  }) {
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
        ...children,
      ],
    );
  }

  Widget _buildLabelsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LABELS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _colors.onSurfaceVariant,
                  letterSpacing: 0.5,
                ),
              ),
              if (widget.onAddLabel != null)
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: IconButton(
                    onPressed: _isAddingLabel ? null : _handleAddLabel,
                    icon: _isAddingLabel
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add, size: 20),
                    color: AppColors.accent,
                    tooltip: 'Add new label',
                  ),
                ),
            ],
          ),
        ),
        _buildAvailableLabels(),
      ],
    );
  }

  Widget _buildAvailableLabels() {
    if (_availableLabels.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _colors.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _colors.outline.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: _colors.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No labels yet.',
                style: TextStyle(fontSize: 13, color: _colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: Wrap(
        alignment: WrapAlignment.start,
        spacing: 10,
        runSpacing: 10,
        children: _availableLabels.map((label) {
          final isSelected = _selectedLabelIds.contains(label.id);
          return InkWell(
            onTap: () {
              setState(() {
                if (isSelected) {
                  _selectedLabelIds.remove(label.id);
                } else {
                  _selectedLabelIds.add(label.id);
                }
              });
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? label.color.withValues(alpha: 0.15)
                    : _colors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? label.color
                      : _colors.outline.withValues(alpha: 0.5),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSelected)
                    Icon(Icons.check_circle, size: 16, color: label.color)
                  else
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: label.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    label.name,
                    style: TextStyle(
                      fontSize: 14,
                      color: isSelected
                          ? _colors.onSurface
                          : _colors.onSurfaceVariant,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    TextInputType? keyboardType,
    bool isRequired = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel(label, isRequired: isRequired),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: _colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _colors.outline.withValues(alpha: 0.5)),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: TextStyle(fontSize: 15, color: _colors.onSurface),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(
                color: _colors.onSurfaceVariant,
                fontSize: 15,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String text, {bool isRequired = false}) {
    return Row(
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _colors.onSurface,
          ),
        ),
        if (isRequired)
          const Text(
            ' *',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.red,
            ),
          ),
      ],
    );
  }

  Future<void> _pickFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'txt', 'jpg', 'jpeg', 'png'],
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final file = result.files.single;
        setState(() {
          _attachments.add(
            SongAttachment(
              name: file.name,
              localPath: file.path,
              fileType: normalizeMediaType(
                file.extension ?? '',
                fileName: file.name,
              ),
              fileSize: file.size,
            ),
          );
        });
      }
    } catch (e) {
      // Handle error
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error picking file: $e')));
      }
    }
  }

  void _removeAttachment(int index) {
    setState(() {
      _attachments.removeAt(index);
    });
  }

  bool _canViewAttachment(SongAttachment attachment) {
    return attachment.localPath != null ||
        (attachment.storagePath != null && widget.onDownloadAttachment != null);
  }

  Future<void> _showAttachmentActions(
    SongAttachment attachment,
    int index, {
    required bool canDownload,
  }) async {
    final action = await showModalBottomSheet<_AttachmentAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: _colors.surface,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('View'),
              enabled: _canViewAttachment(attachment),
              onTap: _canViewAttachment(attachment)
                  ? () => Navigator.pop(sheetContext, _AttachmentAction.view)
                  : null,
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('Download'),
              enabled: canDownload,
              onTap: canDownload
                  ? () =>
                        Navigator.pop(sheetContext, _AttachmentAction.download)
                  : null,
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Remove', style: TextStyle(color: Colors.red)),
              onTap: () =>
                  Navigator.pop(sheetContext, _AttachmentAction.remove),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;

    switch (action) {
      case _AttachmentAction.view:
        await _viewAttachment(attachment);
      case _AttachmentAction.download:
        await _downloadAttachment(attachment);
      case _AttachmentAction.remove:
        _removeAttachment(index);
    }
  }

  Future<void> _viewAttachment(SongAttachment attachment) async {
    try {
      final openAttachment = widget.onOpenAttachment;
      final localPath = attachment.localPath;
      if (openAttachment != null && localPath != null) {
        await openAttachment(localPath, attachment.fileType);
        return;
      }

      final file = await _resolveAttachmentFile(attachment);
      if (openAttachment != null) {
        await openAttachment(file.path, attachment.fileType);
        return;
      }

      final result = await OpenFilex.open(file.path, type: attachment.fileType);
      if (result.type != ResultType.done) {
        throw FileSystemException(result.message, file.path);
      }
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open attachment: $error')),
      );
    }
  }

  Future<File> _resolveAttachmentFile(SongAttachment attachment) async {
    final localPath = attachment.localPath;
    if (localPath != null) {
      final localFile = File(localPath);
      if (await localFile.exists()) return localFile;
    }

    final downloadAttachment = widget.onDownloadAttachment;
    if (attachment.storagePath == null || downloadAttachment == null) {
      throw FileSystemException('Attachment file is unavailable', localPath);
    }

    final bytes = await downloadAttachment(attachment);
    final directory = await getTemporaryDirectory();
    final safeId = (attachment.id ?? 'attachment').replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    final safeName = attachment.name.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    final file = File('${directory.path}/${safeId}_$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _downloadAttachment(SongAttachment attachment) async {
    try {
      final bytes = await widget.onDownloadAttachment!(attachment);
      final directory = await getApplicationDocumentsDirectory();
      final safeName = attachment.name.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      final file = File('${directory.path}/$safeName');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${attachment.name} to ${file.path}')),
      );
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not download attachment: $error')),
      );
    }
  }
}

bool _isSaving = false;
