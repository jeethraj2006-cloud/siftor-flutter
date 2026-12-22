import 'dart:typed_data';

String sanitizeAttachmentFilename(String raw) {
  final base = raw
      .replaceAll('\\', '/')
      .split('/')
      .last
      .replaceAll(RegExp(r'[\x00-\x1F<>:"|?*]'), '_')
      .trim();
  if (base.isEmpty || base == '.' || base == '..') return 'attachment';
  return base;
}

Future<String?> saveAndOpenAttachment({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  return 'Opening file attachments is supported on Android and iOS.';
}
