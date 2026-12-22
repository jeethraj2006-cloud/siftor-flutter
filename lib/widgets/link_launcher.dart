import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [uri] in another app. Shows a message if no app can open it.
/// Tests supply [onOpenLink] to replace the platform call.
Future<bool> launchExternalUri(
  BuildContext context,
  Uri uri, {
  Future<void> Function(Uri uri)? onOpenLink,
}) async {
  if (onOpenLink != null) {
    await onOpenLink(uri);
    return true;
  }
  var launched = false;
  try {
    launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // The platform throws if no app can open the link.
  }
  if (!launched && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Could not open link')),
    );
  }
  return launched;
}
