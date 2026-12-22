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
  double height = 700,
  PendingCardExit? pendingExit,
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
              cards: [email],
              pendingExit: pendingExit,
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
      (const Offset(195, 400), left, TriageAction.later),
      (const Offset(195, 400), right, TriageAction.done),
      (const Offset(195, 90), down, TriageAction.unsub),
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

  testWidgets('Trash does not show the Unsub stamp', (tester) async {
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
    expect(find.text('TRASH'), findsOneWidget);
    // The hint at the bottom also has the word UNSUB, so find the stamp icon.
    expect(find.byIcon(Icons.block_rounded), findsNothing);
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
}
