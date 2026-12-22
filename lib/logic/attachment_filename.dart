import 'email_link_parser.dart';

const int _maxFilenameLength = 80;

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
  if (base.length <= _maxFilenameLength) return base;

  // The file system rejects long names. Keep the extension, because the viewer
  // app depends on it.
  final dot = base.lastIndexOf('.');
  final extension =
      dot > 0 && base.length - dot <= 10 ? base.substring(dot) : '';
  return '${truncateText(base, _maxFilenameLength - extension.length)}$extension';
}
