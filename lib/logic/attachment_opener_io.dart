import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'attachment_filename.dart';

Future<Directory> _attachmentDirectory() async {
  final tempDir = await getTemporaryDirectory();
  return Directory('${tempDir.path}${Platform.pathSeparator}siftor_attachments');
}

/// Writes [bytes] into a temp directory and opens the file natively.
/// Returns `null` on success or a user-facing error message on failure.
Future<String?> saveAndOpenAttachment({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  try {
    final root = await _attachmentDirectory();
    await root.create(recursive: true);
    // A new folder for each file. Two attachments can have the same name, and
    // the first one can still be open in a viewer.
    final dir = await root.createTemp();
    final safeName = sanitizeAttachmentFilename(filename);
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);

    // Many senders label a PDF as a generic binary file, and no viewer opens
    // that type. With no type, the plugin uses the file extension.
    final isGenericType =
        mimeType.isEmpty || mimeType == 'application/octet-stream';
    final result = await OpenFilex.open(
      file.path,
      type: isGenericType ? null : mimeType,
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

/// Deletes the copies of attachments that the user opened.
Future<void> clearAttachmentCache() async {
  try {
    final root = await _attachmentDirectory();
    if (await root.exists()) await root.delete(recursive: true);
  } catch (_) {
    // The operating system also clears this directory.
  }
}
