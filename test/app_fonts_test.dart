import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';

import 'app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the app contains each font style that it uses', () async {
    final bundled = {
      for (final family in await fontManifest())
        for (final font in family['fonts'] as List<dynamic>)
          (
            family['family'],
            font['weight'] ?? 400,
            font['style'] ?? 'normal',
          ),
    };
    const weights = [FontWeight.w400, FontWeight.w500, FontWeight.w600];
    final styles = [
      SiftorTypography.serif(),
      SiftorTypography.serif(style: FontStyle.italic),
      for (final weight in weights) SiftorTypography.sans(weight: weight),
      for (final weight in weights) SiftorTypography.mono(weight: weight),
    ];
    for (final style in styles) {
      expect(
        bundled,
        contains((
          style.fontFamily,
          style.fontWeight!.value,
          (style.fontStyle ?? FontStyle.normal).name,
        )),
      );
    }
  });
}
