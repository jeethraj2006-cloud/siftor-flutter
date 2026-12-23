import 'dart:convert';

import 'package:flutter/services.dart';

Future<List<dynamic>> fontManifest() async =>
    jsonDecode(await rootBundle.loadString('FontManifest.json'))
        as List<dynamic>;

/// Loads the fonts of the app. Without them, each character is a wide square.
Future<void> loadAppFonts() async {
  for (final family in await fontManifest()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in family['fonts'] as List<dynamic>) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}
