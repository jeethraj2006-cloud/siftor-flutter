import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/main.dart';
import 'package:siftor_flutter/widgets/siftor_splash_intro.dart';

void main() {
  const signInChannel = MethodChannel('plugins.flutter.io/google_sign_in');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(signInChannel, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(signInChannel, null);
  });
  testWidgets(
      'SiftorSplashIntro waits for precache + first frame, plays 3 phases, and disposes cleanly',
      (tester) async {
    var finished = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: SiftorSplashIntro(
          onFinished: () => finished++,
        ),
      ),
    );

    // Let the PNG precache decode finish in real async, then fire the
    // post-frame callback that starts the AnimationController.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // Enter (~650ms) uses the exact logo asset.
    await tester.pump(const Duration(milliseconds: 300));
    expect(finished, 0);
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      SiftorSplashIntro.logoAssetPath,
    );

    // Hold (~900ms) centered on screen.
    await tester.pump(const Duration(milliseconds: 800));
    expect(finished, 0);

    // Exit (~550ms) still running at ~1900ms.
    await tester.pump(const Duration(milliseconds: 800));
    expect(finished, 0);

    // Completes right after 2100ms and invokes onFinished exactly once.
    await tester.pump(const Duration(milliseconds: 400));
    expect(finished, 1);

    // Unmounts with zero exceptions or leaked AnimationControllers.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('SiftorApp shows splash on cold start and removes it after finish',
      (tester) async {
    SharedPreferences.setMockInitialValues({'siftor_privacy_seen_v1': true});

    await tester.pumpWidget(const SiftorApp(initialThemeMode: ThemeMode.dark));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SiftorSplashIntro), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(SiftorSplashIntro), findsNothing);
    expect(find.text('Siftor'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    SharedPreferences.setMockInitialValues({'siftor_privacy_seen_v1': true});
    await tester.pumpWidget(
      const SiftorApp(initialThemeMode: ThemeMode.dark, showSplash: false),
    );
    await tester.pump();
    expect(find.byType(SiftorSplashIntro), findsNothing);
  });
}
