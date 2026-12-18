import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/attachment.dart';
import '../icons.dart';

/// Receipts and payslips on the expense and income forms: the files
/// already stored ([existing]) and the ones picked but not saved yet
/// ([pending]). Changes are kept by the form and applied on save.
class AttachmentsField extends StatelessWidget {
  const AttachmentsField({
    super.key,
    required this.existing,
    required this.pending,
    required this.onAdd,
    required this.onRemoveExisting,
    required this.onRemovePending,
    required this.onOpen,
    this.hint = 'Receipt',
    this.onRead,
    this.aiName,
    this.reading = false,
  });

  final List<Attachment> existing;
  final List<NewAttachment> pending;
  final ValueChanged<List<NewAttachment>> onAdd;
  final ValueChanged<Attachment> onRemoveExisting;
  final ValueChanged<NewAttachment> onRemovePending;
  final ValueChanged<Attachment> onOpen;

  /// What the files usually are: "Receipt" or "Payslip".
  final String hint;

  /// Reads a file to fill in the form, on this device or with the AI
  /// service ([ai]); null hides "Read".
  final void Function(NewAttachment file, {required bool ai})? onRead;

  /// The AI service with a key set, e.g. "Claude"; null hides AI reading.
  final String? aiName;

  /// A file is being read: the read actions wait.
  final bool reading;

  static bool _readable(String fileName) {
    final ext = Attachment.extensionOf(fileName);
    return ext == 'pdf' || Attachment.imageExtensions.contains(ext);
  }

  static bool get _hasCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Picks a file, attaches it and reads it.
  Future<void> _scan(BuildContext context, {required bool ai}) async {
    final picked = await _add(context);
    final first = picked.where((f) => _readable(f.fileName)).firstOrNull;
    if (first != null) onRead?.call(first, ai: ai);
  }

  /// Reads a stored file again.
  Future<void> _readStored(
    BuildContext context,
    Attachment a, {
    required bool ai,
  }) async {
    try {
      final bytes = await File(a.path).readAsBytes();
      onRead?.call(
        NewAttachment(fileName: a.fileName, bytes: bytes),
        ai: ai,
      );
    } catch (_) {
      if (context.mounted) {
        showMinimalSnackBar(context, "Couldn't open ${a.fileName}.");
      }
    }
  }

  Future<List<NewAttachment>> _add(BuildContext context) async {
    try {
      final List<NewAttachment> picked;
      if (_hasCamera) {
        bool? camera;
        await showMinimalActionSheet(
          context,
          title: 'Attach a ${hint.toLowerCase()}',
          actions: [
            MinimalActionSheetAction(
              'Take a photo',
              icon: LucideIcons.camera,
              onPressed: () => camera = true,
            ),
            MinimalActionSheetAction(
              'Choose a file',
              icon: LucideIcons.paperclip,
              onPressed: () => camera = false,
            ),
          ],
        );
        if (camera == null) return const [];
        picked = camera! ? await _takePhoto() : await _pickFiles();
      } else {
        picked = await _pickFiles();
      }
      if (picked.isNotEmpty) onAdd(picked);
      return picked;
    } catch (_) {
      if (context.mounted) {
        showMinimalSnackBar(context, "Couldn't read that file.");
      }
      return const [];
    }
  }

  /// The row's actions: Read, Read with AI (when it can be read) and
  /// Remove.
  Widget _actions(
    String fileName,
    VoidCallback onRemove,
    void Function({required bool ai}) read,
  ) {
    final remove = MinimalIconButton(
      LucideIcons.x,
      label: 'Remove $fileName',
      onPressed: onRemove,
    );
    if (onRead == null || !_readable(fileName)) return remove;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MinimalIconButton(
          LucideIcons.scanText,
          label: 'Read $fileName',
          onPressed: reading ? null : () => read(ai: false),
        ),
        if (aiName case final name?)
          MinimalIconButton(
            LucideIcons.sparkles,
            label: 'Read $fileName with $name',
            onPressed: reading ? null : () => read(ai: true),
          ),
        remove,
      ],
    );
  }

  static Future<List<NewAttachment>> _pickFiles() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Attach receipts or payslips',
      type: FileType.custom,
      allowedExtensions: Attachment.pickableExtensions,
    );
    return [
      for (final f in files)
        NewAttachment(fileName: f.name, bytes: await f.xFile.readAsBytes()),
    ];
  }

  static Future<List<NewAttachment>> _takePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      imageQuality: 85,
    );
    if (photo == null) return const [];
    return [
      NewAttachment(fileName: photo.name, bytes: await photo.readAsBytes()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // The form section above keeps its select rows to a 320 measure; end
    // on the same edge instead of spanning the page on desktop.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: _section(context),
      ),
    );
  }

  Widget _section(BuildContext context) {
    return MinimalFormSection(
      title: 'Attachments',
      children: [
        if (onRead != null)
          MinimalListTile(
            key: const ValueKey('read-receipt'),
            title: reading ? 'Reading…' : 'Read a ${hint.toLowerCase()}',
            subtitle: reading
                ? 'Looking for the amount, date and name'
                : 'Fills in the amount, date and note from a photo or PDF. '
                      'Read on this device.',
            icon: LucideIcons.scanText,
            enabled: !reading,
            onTap: () => _scan(context, ai: false),
          ),
        if (onRead != null && aiName != null && !reading)
          MinimalListTile(
            key: const ValueKey('read-receipt-ai'),
            title: 'Read with $aiName',
            subtitle:
                'Sends the file to $aiName with your API key. Better with '
                'crumpled or handwritten receipts, and picks a category.',
            icon: LucideIcons.sparkles,
            onTap: () => _scan(context, ai: true),
          ),
        for (final a in existing)
          MinimalListTile(
            key: ValueKey('attachment-${a.id}'),
            title: a.fileName,
            subtitle: '${fileSizeText(a.sizeBytes)} · tap to open',
            leading: _Thumb(
              image: a.isImage ? FileImage(File(a.path)) : null,
              isPdf: a.extension == 'pdf',
            ),
            leadingWidth: 40,
            trailing: _actions(
              a.fileName,
              () => onRemoveExisting(a),
              ({required ai}) => _readStored(context, a, ai: ai),
            ),
            onTap: () => onOpen(a),
          ),
        for (final f in pending)
          MinimalListTile(
            title: f.fileName,
            subtitle: '${fileSizeText(f.bytes.length)} · added when you save',
            leading: _Thumb(
              image:
                  Attachment.imageExtensions.contains(
                    Attachment.extensionOf(f.fileName),
                  )
                  ? MemoryImage(f.bytes)
                  : null,
              isPdf: Attachment.extensionOf(f.fileName) == 'pdf',
            ),
            leadingWidth: 40,
            trailing: _actions(
              f.fileName,
              () => onRemovePending(f),
              ({required ai}) => onRead?.call(f, ai: ai),
            ),
          ),
        MinimalListTile(
          key: const ValueKey('attach-file'),
          title: existing.isEmpty && pending.isEmpty
              ? 'Attach a ${hint.toLowerCase()}'
              : 'Attach another file',
          subtitle: _hasCamera
              ? 'Take a photo, or choose an image or PDF'
              : 'Choose an image or PDF',
          icon: LucideIcons.paperclip,
          onTap: () => _add(context),
        ),
      ],
    );
  }
}

/// `48.2 KB`, `1.3 MB`.
String fileSizeText(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.image, required this.isPdf});

  final ImageProvider? image;
  final bool isPdf;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    final image = this.image;
    if (image == null) {
      return MinimalIconTile(isPdf ? LucideIcons.fileText : LucideIcons.file);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(t.smallRadius),
      child: Image(
        image: ResizeImage(image, width: 96),
        width: 32,
        height: 32,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const MinimalIconTile(LucideIcons.image),
      ),
    );
  }
}
