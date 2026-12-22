import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/data/mock_emails.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/confirm_dialog.dart';
import 'package:siftor_flutter/widgets/inbox_zero_view.dart';
import 'package:siftor_flutter/widgets/saved_later_view.dart';
import 'package:siftor_flutter/widgets/swipe_card_deck.dart';

final List<ScoredEmail> _demo = defaultPriorityScorer.sortInbox(kDemoMockEmails);

/// Demo emails without HTML, so that each subject and body is simple text.
final List<ScoredEmail> _plain =
    _demo.where((e) => e.bodyHtml == null).take(4).toList();

class _NoGmail extends GmailService {
  @override
  Future<String?> trySilentSignIn() async => null;
}

Future<List<dynamic>> _fontManifest() async =>
    jsonDecode(await rootBundle.loadString('FontManifest.json'))
        as List<dynamic>;

/// Loads the fonts of the app. Without them, each character is a wide square.
Future<void> _loadFonts() async {
  for (final family in await _fontManifest()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in family['fonts'] as List<dynamic>) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpHome(
  WidgetTester tester, {
  Size size = const Size(411, 914),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({'siftor_privacy_seen_v1': true});
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSiftorTheme(Brightness.light),
      home: SiftorHomeScreen(
        isDarkMode: false,
        onToggleTheme: () {},
        gmailService: _NoGmail(),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _pumpDeck(
  WidgetTester tester,
  List<ScoredEmail> cards, {
  void Function(ScoredEmail email, TriageAction action)? onSwipeCommit,
  Duration wait = const Duration(milliseconds: 300),
  double height = 700,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSiftorTheme(Brightness.light),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 390,
            height: height,
            child: SwipeCardDeck(
              cards: cards,
              pendingExit: null,
              onSwipeCommit: onSwipeCommit ?? (_, _) {},
              onClearPendingExit: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(wait);
}

Finder _card(ScoredEmail email) => find.byKey(ValueKey(email.id));

/// The visible area of a card. The clip is inside all of its transforms.
Rect _cardRect(WidgetTester tester, ScoredEmail email) => tester.getRect(
      find.descendant(of: _card(email), matching: find.byType(ClipRRect)).first,
    );

Future<bool> _pressBack(WidgetTester tester) async {
  final isHandled = await tester.binding.handlePopRoute();
  await _settle(tester);
  return isHandled;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  test('the app contains each font style that it uses', () async {
    final bundled = {
      for (final family in await _fontManifest())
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

  group('card stack', () {
    testWidgets('the next two cards show below the top card', (tester) async {
      await _pumpDeck(tester, _plain);
      final rects = [for (final e in _plain.take(3)) _cardRect(tester, e)];
      expect(rects[1].bottom, greaterThan(rects[0].bottom + 5));
      expect(rects[2].bottom, greaterThan(rects[1].bottom + 5));
      expect(
        rects[2].bottom,
        closeTo(rects[0].bottom + SwipeCardDeck.peekExtent, 0.5),
      );
      expect(rects[1].width, lessThan(rects[0].width));
    });

    testWidgets('each card is opaque, so no text shows through', (tester) async {
      await _pumpDeck(tester, _plain);
      final opacities = tester.widgetList<Opacity>(
        find.descendant(
          of: find.byType(SwipeCardDeck),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacities, isNotEmpty);
      expect(opacities.map((o) => o.opacity), everyElement(1.0));
    });

    testWidgets('a screen reader reads only the top card', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpDeck(tester, _plain);
      String pattern(int i) => RegExp.escape(_plain[i].subject);
      expect(find.bySemanticsLabel(RegExp(pattern(0))), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(pattern(1))), findsNothing);
      semantics.dispose();
    });

    testWidgets('the Unsub stamp stays near the top of the card',
        (tester) async {
      await _pumpDeck(tester, _plain);
      final gesture = await tester.startGesture(const Offset(195, 60));
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, 14));
      }
      await tester.pump();
      final stamp = tester.getCenter(find.byIcon(Icons.block_rounded));
      final card = _cardRect(tester, _plain.first);
      expect(stamp.dy - card.top, lessThan(card.height / 4));
      await gesture.moveBy(const Offset(0, -112));
      await gesture.up();
      await _settle(tester);
    });

    testWidgets('a card keeps its state when it moves to the top',
        (tester) async {
      var cards = _plain;
      await _pumpDeck(tester, cards);
      final subject = find.text(_plain[1].subject);
      final before = tester.element(subject);
      cards = cards.sublist(1);
      await _pumpDeck(tester, cards);
      expect(identical(tester.element(subject), before), isTrue);
    });

    testWidgets('a drag on the header scrolls a card that is too short',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final swiped = <TriageAction>[];
      await _pumpDeck(
        tester,
        _plain,
        height: 380,
        onSwipeCommit: (_, action) => swiped.add(action),
      );
      expect(tester.takeException(), isNull);
      final avatar = find.text(_plain[0].item.avatarInitials);
      final before = tester.getTopLeft(avatar).dy;
      await tester.drag(avatar, const Offset(0, -120));
      await _settle(tester);
      expect(tester.getTopLeft(avatar).dy, lessThan(before - 60));
      expect(swiped, isEmpty);
    });

    testWidgets('Undo brings the card back from the side where it left',
        (tester) async {
      final swiped = <TriageAction>[];
      await _pumpDeck(
        tester,
        _plain,
        onSwipeCommit: (_, action) => swiped.add(action),
      );
      await tester.fling(_card(_plain[0]), const Offset(-250, 0), 1500);
      await _settle(tester);
      expect(swiped, [TriageAction.later]);
      await _pumpDeck(tester, _plain.sublist(1));

      // Undo puts the card on top again.
      await _pumpDeck(
        tester,
        _plain,
        wait: const Duration(milliseconds: 16),
      );
      expect(_cardRect(tester, _plain[0]).right, lessThan(0));
      await _settle(tester);
      expect(_cardRect(tester, _plain[0]).left, closeTo(1, 1));
    });
  });

  group('Back button', () {
    testWidgets('returns to the stack before it closes the app',
        (tester) async {
      await _pumpHome(tester);
      await tester.tap(find.text('LIST'));
      await _settle(tester);
      expect(await _pressBack(tester), isTrue);
      expect(find.byType(SwipeCardDeck), findsOneWidget);

      await tester.tap(find.byTooltip('Saved for later'));
      await _settle(tester);
      expect(find.byType(SavedLaterView), findsOneWidget);
      expect(await _pressBack(tester), isTrue);
      expect(find.byType(SwipeCardDeck), findsOneWidget);
    });

    testWidgets('clears the selection first', (tester) async {
      await _pumpHome(tester);
      await tester.tap(find.text('LIST'));
      await _settle(tester);
      await tester.tap(find.text('SELECT ALL'));
      await _settle(tester);
      expect(find.text('12 SELECTED'), findsOneWidget);
      await _pressBack(tester);
      expect(find.text('12 SELECTED'), findsNothing);
      expect(find.text('LIST'), findsOneWidget);
      expect(find.byType(SwipeCardDeck), findsNothing);
    });
  });

  group('reply draft', () {
    testWidgets('a tap outside the sheet keeps the text', (tester) async {
      await _pumpHome(tester);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'half a reply');
      await tester.pump();
      await tester.tapAt(const Offset(200, 20));
      await _settle(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Draft kept'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);

      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await _settle(tester);
      expect(find.text('half a reply'), findsOneWidget);
    });

    testWidgets('a sent reply leaves no draft', (tester) async {
      await _pumpHome(tester);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'a full reply');
      await tester.pump();
      await tester.tap(find.text('SEND REPLY'));
      await _settle(tester);
      expect(find.textContaining('Draft kept'), findsNothing);
      await tester.tap(find.byTooltip('Undo last swipe'));
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await _settle(tester);
      expect(find.text('a full reply'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('large text on a small phone', () {
    const small = Size(360, 640);

    // Android permits text that is two times the usual size.
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('no view overflows at $scale', (tester) async {
        await _pumpHome(tester, size: small, textScale: scale);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await _settle(tester);
        await tester.tapAt(const Offset(180, 4));
        await _settle(tester);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Save for later'));
        await _settle(tester);
        await tester.tap(find.text('LIST'));
        await _settle(tester);
        await tester.tap(find.text('SELECT ALL'));
        await _settle(tester);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Clear selection'));
        await _settle(tester);
        await tester.tap(find.byTooltip('Saved for later, 1'));
        await _settle(tester);
        expect(find.byType(SavedLaterView), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 6));
      });

      testWidgets('no dialog or empty view overflows at $scale',
          (tester) async {
        tester.view.physicalSize = small;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildSiftorTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => Stack(
                  children: [
                    InboxZeroView(
                      sourceMode: DataSourceMode.gmail,
                      emailsCleared: 128,
                      newslettersMuted: 12,
                      estimatedMinutesSaved: 69,
                      savedCount: 24,
                      onReloadDemo: () {},
                      onRefreshGmail: () {},
                      onOpenSaved: () {},
                      onUndo: () {},
                    ),
                    TextButton(
                      onPressed: () => showSiftorConfirmDialog(
                        context: context,
                        title: 'Archive 12 emails & mute 9 senders?',
                        description: 'This removes the INBOX label. ' * 6,
                        preview: 'A long reply. ' * 60,
                        confirmLabel: 'Archive & Mute',
                      ),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('open'));
        await _settle(tester);
        expect(find.text('ARCHIVE & MUTE'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('each button in the header and the list has a label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpHome(tester);
    await tester.tap(find.text('LIST'));
    await _settle(tester);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });
}
