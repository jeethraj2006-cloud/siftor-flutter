import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/siftor_loading_view.dart';

void main() {
  testWidgets(
      'SiftorLoadingView renders, animates, and disposes cleanly in light and dark modes',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSiftorTheme(brightness),
          home: const Scaffold(
            body: SiftorLoadingView(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('SIFTING INBOX...'), findsOneWidget);
      expect(
        find.text('Sorting human mail first on your device'),
        findsOneWidget,
      );
      expect(find.byType(CustomPaint), findsWidgets);

      // Unmount to verify both AnimationControllers dispose without leaks.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    }
  });
}
