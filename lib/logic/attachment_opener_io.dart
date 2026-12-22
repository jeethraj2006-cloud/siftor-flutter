import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Sanitizes an attachment filename to prevent path traversal when saving to
/// the app's temporary cache directory.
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

/// Writes [bytes] into a temp directory and opens the file natively.
/// Returns `null` on success or a user-facing error message on failure.
Future<String?> saveAndOpenAttachment({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  try {
    final tempDir = await getTemporaryDirectory();
    final dir = Directory('${tempDir.path}${Platform.pathSeparator}siftor_attachments');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final safeName = sanitizeAttachmentFilename(filename);
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);

    final result = await OpenFilex.open(
      file.path,
      type: mimeType.isNotEmpty ? mimeType : null,
    );
    if (result.type != ResultType.done) {
      return result.message.isNotEmpty
          ? result.message
          : 'No app found to open $safeName';
    }
    return null;
  } catch (err) {
    return 'Could not open attachment: $err';
  }
}
