import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../models/models.dart';
import '../services/files.dart';
import '../services/student_repo.dart';
import 'common.dart';

/// Buttons for the three ways to add a file; returns the chosen file.
class AddAttachmentButtons extends StatelessWidget {
  const AddAttachmentButtons({super.key, required this.onAdded});
  final ValueChanged<NewAttachment> onAdded;

  Future<void> _run(BuildContext context, Future<NewAttachment?> Function() pick) async {
    try {
      final f = await pick();
      if (f != null) onAdded(f);
    } on FileTooLarge catch (e) {
      if (context.mounted) {
        showMessage(
            context,
            'حجم الملف ${sizeLabel(e.sizeBytes)} أكبر من الحد المسموح '
            '(${sizeLabel(maxAttachmentBytes)}). صغّر الملف أو صوّره كصورة.',
            error: true);
      }
    } catch (e) {
      if (context.mounted) showMessage(context, 'تعذّر إضافة الملف: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () => _run(context, pickFromCamera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('التقاط صورة بالكاميرا'),
        ),
        OutlinedButton.icon(
          onPressed: () => _run(context, pickImageFile),
          icon: const Icon(Icons.image_outlined),
          label: const Text('صورة من الجهاز'),
        ),
        OutlinedButton.icon(
          onPressed: () => _run(context, pickPdfFile),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('ملف PDF'),
        ),
      ]);
}

/// A saved attachment row; tapping opens it.
class AttachmentTile extends StatelessWidget {
  const AttachmentTile(this.a, {super.key, this.trailing});
  final AttachmentMeta a;
  final Widget? trailing;

  Future<void> _open(BuildContext context) async {
    try {
      final bytes = await StudentRepo.instance.attachmentBytes(a.id);
      openInNewTab(bytes, a.mimeType);
    } catch (e) {
      if (context.mounted) showMessage(context, 'تعذّر فتح الملف', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(a.isPdf ? Icons.picture_as_pdf : Icons.image, color: Colors.grey.shade700),
        title: Text(a.fileName),
        subtitle: Text('${sizeLabel(a.sizeBytes)} · ${a.uploadedByName} · ${formatDate(a.uploadedAt)}'),
        onTap: () => _open(context),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (a.state == 'pending') const Pill('بانتظار الموافقة', color: Colors.orange),
          ?trailing,
        ]),
      );
}

/// A file picked in a form and not saved yet.
class NewAttachmentTile extends StatelessWidget {
  const NewAttachmentTile(this.f, {super.key, required this.onRemove});
  final NewAttachment f;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(f.mimeType == 'application/pdf' ? Icons.picture_as_pdf : Icons.image,
            color: Colors.green.shade700),
        title: Text(f.fileName),
        subtitle: Text('${sizeLabel(f.bytes.length)} · جديد'),
        onTap: () => openInNewTab(f.bytes, f.mimeType),
        trailing: IconButton(
          tooltip: 'إزالة',
          icon: const Icon(Icons.close),
          onPressed: onRemove,
        ),
      );
}
