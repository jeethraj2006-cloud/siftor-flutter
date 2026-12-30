import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/swipe_card_deck.dart';

ScoredEmail _email({
  String id = 'm1',
  String subject = 'Hello',
  String snippet = 'Body',
}) =>
    defaultPriorityScorer.sortInbox([
      GmailService.mapMessageToEmailItem(
        gmail.Message(
          id: id,
          snippet: snippet,
          payload: gmail.MessagePart(
            headers: [
              gmail.MessagePartHeader(name: 'From', value: 'Sam <s@x.com>'),
              gmail.MessagePartHeader(name: 'Subject', value: subject),
            ],
          ),
        ),
      ),
    ]).single;

Future<List<TriageAction>> _pumpDeck(
  WidgetTester tester,
  ScoredEmail email, {
  List<ScoredEmail> behind = const [],
  double height = 700,
  PendingCardExit? pendingExit,
  PendingCardExit? undoneExit,
  List<TriageAction>? log,
}) async {
  final swiped = log ?? <TriageAction>[];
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
              cards: [email, ...behind],
              pendingExit: pendingExit,
              undoneExit: undoneExit,
              onSwipeCommit: (_, action) => swiped.add(action),
              onClearPendingExit: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return swiped;
}

/// Drags 200 px in [direction] and pauses. Then this flicks in [release].
Future<void> _dragThenRelease(
  WidgetTester tester,
  Offset start,
  Offset direction,
  Offset release,
) async {
  final gesture = await tester.startGesture(start);
  for (var i = 1; i <= 8; i++) {
    await gesture.moveBy(
      direction * 25,
      timeStamp: Duration(milliseconds: 16 * i),
    );
  }
  for (var i = 1; i <= 4; i++) {
    await gesture.moveBy(
      release * 20,
      timeStamp: Duration(milliseconds: 200 + 10 * i),
    );
  }
  await gesture.up(timeStamp: const Duration(milliseconds: 242));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The visible area of a card. The clip is inside all of its transforms.
Rect _cardRect(WidgetTester tester, ScoredEmail email) => tester.getRect(
      find
          .descendant(
            of: find.byKey(ValueKey(email.id)),
            matching: find.byType(ClipRRect),
          )
          .first,
    );

Iterable<double> _opacities(WidgetTester tester) => tester
    .widgetList<Opacity>(
      find.descendant(
        of: find.byType(SwipeCardDeck),
        matching: find.byType(Opacity),
      ),
    )
    .map((o) => o.opacity);

void main() {
  const left = Offset(-1, 0), right = Offset(1, 0);
  const up = Offset(0, -1), down = Offset(0, 1);

  testWidgets('a flick back to the center cancels the swipe', (tester) async {
    final swiped = await _pumpDeck(tester, _email());
    const body = Offset(195, 400);
    await _dragThenRelease(tester, body, left, right);
    await _dragThenRelease(tester, body, right, left);
    await _dragThenRelease(tester, const Offset(195, 90), down, up);
    expect(swiped, isEmpty);
  });

  testWidgets('a flick in the direction of the drag commits', (tester) async {
    for (final (start, direction, action) in [
      (const Offset(195, 400), left, TriageAction.trash),
      (const Offset(195, 400), right, TriageAction.done),
      (const Offset(195, 90), down, TriageAction.star),
    ]) {
      final swiped = await _pumpDeck(tester, _email());
      await _dragThenRelease(tester, start, direction, direction);
      expect(swiped, [action]);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a drag does not swipe a card that appears during the drag',
      (tester) async {
    final swiped = <TriageAction>[];
    await _pumpDeck(tester, _email(), log: swiped);
    final gesture = await tester.startGesture(const Offset(195, 400));
    await gesture.moveBy(const Offset(60, 0));
    await gesture.moveBy(const Offset(60, 0));
    await _pumpDeck(tester, _email(id: 'm2'), log: swiped);
    await gesture.moveBy(const Offset(150, 0));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(swiped, isEmpty);

    // The next drag works.
    await _dragThenRelease(tester, const Offset(195, 400), right, right);
    expect(swiped, [TriageAction.done]);
  });

  testWidgets('Trash exits left and shows the Trash stamp (not Unsub)',
      (tester) async {
    final email = _email();
    await _pumpDeck(tester, email);
    await _pumpDeck(
      tester,
      email,
      pendingExit: const PendingCardExit(
        emailId: 'gmail-m1',
        direction: TriageAction.trash,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('TRASH'), findsWidgets);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(find.text('UNSUB'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('a long subject does not overflow a small card', (tester) async {
    await _pumpDeck(tester, _email(subject: 'Quarterly plan ' * 30),
        height: 420);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an emoji at the length limit does not break the card',
      (tester) async {
    final email = _email(snippet: '${'a' * 3499}😀 tail');
    await _pumpDeck(tester, email);
    expect(tester.takeException(), isNull);
    expect(email.body.length, 3499);
  });

  testWidgets('short card height does not overflow vertically', (tester) async {
    await _pumpDeck(
      tester,
      _email(
        subject: 'Very long subject line that wraps several times ' * 3,
        snippet: 'Body line ' * 40,
      ),
      height: 260,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching cards while scrolled does not throw null error',
      (tester) async {
    final first = _email(id: 'm1', subject: 'Card One', snippet: 'line\n\n' * 60);
    final second = _email(id: 'm2', subject: 'Card Two', snippet: 'Short body');
    await _pumpDeck(tester, first);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
    await tester.pump();
    await _pumpDeck(tester, second);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Card Two'), findsOneWidget);
  });

  group('stack', () {
    final cards = [
      for (var i = 1; i <= 4; i++) _email(id: 'm$i', subject: 'Card $i'),
    ];
    final top = cards.first;

    Future<void> pumpStack(WidgetTester tester) async {
      await _pumpDeck(tester, top, behind: cards.sublist(1));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('the next two cards show below the top card', (tester) async {
      await pumpStack(tester);
      final rects = [for (final e in cards.take(3)) _cardRect(tester, e)];
      expect(rects[1].bottom, greaterThan(rects[0].bottom + 5));
      expect(
        rects[2].bottom,
        closeTo(rects[0].bottom + SwipeCardDeck.peekExtent, 0.5),
      );
      expect(rects[1].width, lessThan(rects[0].width));
    });

    testWidgets('each card is opaque, so no text shows through',
        (tester) async {
      await pumpStack(tester);
      expect(_opacities(tester), isNotEmpty);
      expect(_opacities(tester), everyElement(1.0));
    });

    testWidgets('a screen reader reads only the top card', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpStack(tester);
      expect(find.bySemanticsLabel(RegExp('Card 1')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Card 2')), findsNothing);
      semantics.dispose();
    });

    testWidgets('the blue Star stamp stays near the top of the card',
        (tester) async {
      await pumpStack(tester);
      final gesture = await tester.startGesture(const Offset(195, 60));
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, 14));
      }
      await tester.pump();
      final starIcon = find.byIcon(Icons.star_rounded);
      expect(starIcon, findsOneWidget);
      final iconWidget = tester.widget<Icon>(starIcon);
      expect(iconWidget.color, SiftorColors.light.star);
      final stamp = tester.getCenter(starIcon);
      final card = _cardRect(tester, top);
      expect(stamp.dy - card.top, lessThan(card.height / 4));
      await gesture.moveBy(const Offset(0, -112));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('a card keeps its state when it moves to the top',
        (tester) async {
      await pumpStack(tester);
      final subject = find.text('Card 2');
      final before = tester.element(subject);
      await _pumpDeck(tester, cards[1], behind: cards.sublist(2));
      expect(identical(tester.element(subject), before), isTrue);
    });

    testWidgets('a drag on the header scrolls a card that is too short',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final swiped = await _pumpDeck(tester, top, height: 380);
      final avatar = find.text(top.avatarInitials);
      final before = tester.getTopLeft(avatar).dy;
      await tester.drag(avatar, const Offset(0, -120));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(avatar).dy, lessThan(before - 60));
      expect(swiped, isEmpty);
    });

    for (final (action, isAway, stamp) in <(
      TriageAction,
      bool Function(Rect card),
      IconData
    )>[
      (TriageAction.later, (r) => r.right < 0, Icons.schedule_rounded),
      (TriageAction.trash, (r) => r.right < 0, Icons.delete_outline_rounded),
      (TriageAction.done, (r) => r.left > 390, Icons.check_rounded),
      (TriageAction.unsub, (r) => r.top > 350, Icons.block_rounded),
      (TriageAction.star, (r) => r.top > 350, Icons.star_rounded),
    ]) {
      testWidgets('Undo of ${action.name} slides the card back in',
          (tester) async {
        final exit = PendingCardExit(emailId: top.id, direction: action);
        // The first deck is on screen. The second deck is new, for example
        // after Inbox Zero.
        for (final isNewDeck in [false, true]) {
          await tester.pumpWidget(const SizedBox());
          if (!isNewDeck) {
            await _pumpDeck(tester, cards[1], behind: cards.sublist(2));
            await tester.pump(const Duration(milliseconds: 300));
          }
          await _pumpDeck(
            tester,
            top,
            behind: cards.sublist(1),
            undoneExit: exit,
          );
          await tester.pump(const Duration(milliseconds: 16));
          expect(isAway(_cardRect(tester, top)), isTrue);
          expect(find.byIcon(stamp), findsOneWidget);
          // The text of two emails must not mix.
          final card = find.byKey(ValueKey(top.id));
          final fade = find.ancestor(
            of: find.descendant(of: card, matching: find.byType(ClipRRect)),
            matching: find.descendant(of: card, matching: find.byType(Opacity)),
          );
          expect(
            tester.widgetList<Opacity>(fade).map((o) => o.opacity),
            everyElement(1.0),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(_cardRect(tester, top).left, closeTo(1, 1));
          expect(find.byIcon(stamp), findsNothing);
        }
      });
    }
  });
}
