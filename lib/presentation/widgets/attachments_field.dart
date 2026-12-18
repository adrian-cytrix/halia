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
  });

  final List<Attachment> existing;
  final List<NewAttachment> pending;
  final ValueChanged<List<NewAttachment>> onAdd;
  final ValueChanged<Attachment> onRemoveExisting;
  final ValueChanged<NewAttachment> onRemovePending;
  final ValueChanged<Attachment> onOpen;

  /// What the files usually are: "Receipt" or "Payslip".
  final String hint;

  static bool get _hasCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _add(BuildContext context) async {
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
        if (camera == null) return;
        picked = camera! ? await _takePhoto() : await _pickFiles();
      } else {
        picked = await _pickFiles();
      }
      if (picked.isNotEmpty) onAdd(picked);
    } catch (_) {
      if (context.mounted) {
        showMinimalSnackBar(context, "Couldn't read that file.");
      }
    }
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
            trailing: MinimalIconButton(
              LucideIcons.x,
              label: 'Remove ${a.fileName}',
              onPressed: () => onRemoveExisting(a),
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
            trailing: MinimalIconButton(
              LucideIcons.x,
              label: 'Remove ${f.fileName}',
              onPressed: () => onRemovePending(f),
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
