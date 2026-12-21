import 'package:url_launcher/url_launcher.dart';

class StudioAppPromo {
  const StudioAppPromo({
    required this.id,
    required this.name,
    required this.tagline,
    required this.url,
    this.badge,
  });

  final String id;
  final String name;
  final String tagline;
  final String url;
  final String? badge;
}

class SafeStudioAppPromo {
  const SafeStudioAppPromo({
    required this.promo,
    required this.safeUri,
  });

  final StudioAppPromo promo;
  final Uri safeUri;

  String get id => promo.id;
  String get name => promo.name;
  String get tagline => promo.tagline;
  String? get badge => promo.badge;
}

/// Single master switch for all "More from the Studio" cross-promotion slots.
/// When false (default), nothing renders in the UI—zero clutter, zero empty boxes.
const bool kStudioPromosEnabled = false;

/// Destination for the subtle "Built by Siftor Studio →" footer link
/// when kStudioPromosEnabled is true and no studio app URL takes precedence.
const String kStudioHomeUrl = 'https://siftor.app';

/// Future studio apps showcased across the reserved editorial slots.
/// Example entry:
/// ```dart
/// StudioAppPromo(
///   id: 'ledger',
///   name: 'Ledger',
///   tagline: 'Calm offline receipt tracking with zero cloud sync.',
///   url: 'https://example.com/ledger',
///   badge: 'New',
/// ),
/// ```
const List<StudioAppPromo> kStudioApps = <StudioAppPromo>[];

Uri? getSafePromoUri(String rawUrl) {
  final parsed = Uri.tryParse(rawUrl.trim());
  if (parsed == null) return null;
  if ((parsed.scheme == 'https' || parsed.scheme == 'http') &&
      parsed.host.isNotEmpty) {
    return parsed;
  }
  return null;
}

List<SafeStudioAppPromo> getVisibleStudioApps() {
  if (!kStudioPromosEnabled) return const [];
  final results = <SafeStudioAppPromo>[];
  for (final app in kStudioApps) {
    final safeUri = getSafePromoUri(app.url);
    if (safeUri != null) {
      results.add(SafeStudioAppPromo(promo: app, safeUri: safeUri));
    }
  }
  return results;
}

Uri? getStudioFooterUri() {
  if (!kStudioPromosEnabled) return null;
  final visible = getVisibleStudioApps();
  return visible.isNotEmpty ? visible.first.safeUri : getSafePromoUri(kStudioHomeUrl);
}

Future<void> openStudioPromoUri(Uri uri) async {
  if (uri.scheme != 'https' && uri.scheme != 'http') return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
