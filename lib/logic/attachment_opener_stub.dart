import 'dart:typed_data';

Future<String?> saveAndOpenAttachment({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  return 'Opening file attachments is supported on Android and iOS.';
}

Future<void> clearAttachmentCache() async {}
