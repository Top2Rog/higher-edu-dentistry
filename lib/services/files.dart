import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

import 'student_repo.dart';

/// A Firestore document holds at most 1 MiB, so each file is kept under this.
const int maxAttachmentBytes = 900 * 1024;

class FileTooLarge implements Exception {
  FileTooLarge(this.sizeBytes);
  final int sizeBytes;
}

String sizeLabel(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} ميغابايت'
    : '${(bytes / 1024).round()} كيلوبايت';

/// Photo taken with the device camera. On a desktop browser this opens a file
/// chooser instead, because browsers only expose the camera this way on phones.
Future<NewAttachment?> pickFromCamera() async {
  final x = await ImagePicker().pickImage(source: ImageSource.camera);
  if (x == null) return null;
  return _compressed(await x.readAsBytes(), x.name);
}

Future<NewAttachment?> pickImageFile() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['jpg', 'jpeg', 'png'],
  );
  if (files.isEmpty) return null;
  return _compressed(await files.first.readAsBytes(), files.first.name);
}

Future<NewAttachment?> pickPdfFile() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
  );
  if (files.isEmpty) return null;
  final bytes = await files.first.readAsBytes();
  if (bytes.length > maxAttachmentBytes) throw FileTooLarge(bytes.length);
  return NewAttachment(fileName: files.first.name, mimeType: 'application/pdf', bytes: bytes);
}

/// Shrinks a photo to JPEG until it fits under [maxAttachmentBytes].
NewAttachment _compressed(Uint8List bytes, String name) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw Exception('تعذّرت قراءة الصورة');
  final baseName = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
  for (final side in [2000, 1600, 1280, 1024, 800]) {
    final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
    final resized = longest > side
        ? (decoded.width >= decoded.height
            ? img.copyResize(decoded, width: side)
            : img.copyResize(decoded, height: side))
        : decoded;
    for (final quality in [85, 70, 55]) {
      final out = img.encodeJpg(resized, quality: quality);
      if (out.length <= maxAttachmentBytes) {
        return NewAttachment(fileName: '$baseName.jpg', mimeType: 'image/jpeg', bytes: out);
      }
    }
  }
  throw FileTooLarge(bytes.length);
}

/// Opens a file in a new browser tab (images and PDFs display there; the
/// browser offers to save them).
void openInNewTab(Uint8List bytes, String mimeType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  web.window.open(url, '_blank');
}
