import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/data/mock_emails.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/inbox_zero_view.dart';
import 'package:siftor_flutter/widgets/saved_later_view.dart';
import 'package:siftor_flutter/widgets/siftor_loading_view.dart';
import 'package:siftor_flutter/widgets/swipe_card_deck.dart';

import 'app_fonts.dart';

final List<ScoredEmail> _demo = defaultPriorityScorer.sortInbox(kDemoMockEmails);

class _FakeGmail extends GmailService {
  /// A request waits for its gate, if there is one.
  Completer<void>? signInGate;
  Completer<void>? fetchGate;

  /// The number of pages. Each page has 20 new emails.
  int pages = 1;

  @override
  bool get isConnected => true;

  @override
  Future<String?> trySilentSignIn() async => null;

  @override
  Future<String> signIn() async {
    await signInGate?.future;
    return 'me@example.com';
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({int maxResults = 50, String? pageToken}) async {
    await fetchGate?.future;
    final page = int.parse(pageToken ?? '1');
    return (
      email: 'a.very.long.address.for.this.test@example.com',
      messages: [
        for (var i = page * 20 - 19; i <= page * 20; i++)
          GmailService.mapMessageToEmailItem(
            gmail.Message(
              id: 'm$i',
              internalDate: '${1000000 - i}',
              labelIds: ['INBOX', 'UNREAD'],
              snippet: 'Body $i',
              payload: gmail.MessagePart(
                headers: [
                  gmail.MessagePartHeader(
                    name: 'From',
                    value: 'Person $i <person$i@example.com>',
                  ),
                  gmail.MessagePartHeader(name: 'Subject', value: 'Subject $i'),
                  gmail.MessagePartHeader(
                    name: 'List-Unsubscribe',
                    value: '<https://example.com/unsubscribe>',
                  ),
                ],
              ),
            ),
          ),
      ],
      nextPageToken: page < pages ? '${page + 1}' : null,
    );
  }

  @override
  Future<void> markAsRead(String gmailId) async {}
  @override
  Future<void> archiveMessage(String gmailId) async {}
  @override
  Future<void> trashMessage(String gmailId) async {}
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _endToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
}

Future<void> _pumpHome(
  WidgetTester tester, {
  Size size = const Size(411, 914),
  double textScale = 1,
  bool isFirstStart = false,
  _FakeGmail? service,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({
    'siftor_privacy_seen_v1': !isFirstStart,
    'siftor_muted_senders_v1': ['a.long.sender.address@newsletter.example.com'],
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSiftorTheme(Brightness.light),
      home: SiftorHomeScreen(
        isDarkMode: false,
        onToggleTheme: () {},
        gmailService: service ?? _FakeGmail(),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty &&
      Scrollable.maybeOf(finder.evaluate().last) != null) {
    await tester.ensureVisible(finder.last);
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.tap(finder.last);
  await _settle(tester);
}

Future<void> _tapText(WidgetTester tester, String text) =>
    _tap(tester, find.text(text));
Future<void> _tapTooltip(WidgetTester tester, String tooltip) =>
    _tap(tester, find.byTooltip(tooltip));

final Finder _mic = find.byIcon(Icons.mic_none_rounded);

Future<bool> _pressBack(WidgetTester tester) async {
  final isHandled = await tester.binding.handlePopRoute();
  await _settle(tester);
  return isHandled;
}

/// Each control needs a label and a touch area of at least 40 x 40 px. A link
/// in the text of an email and a text field are not in this check.
void _expectGoodControls(WidgetTester tester, String view) {
  for (final node in tester.semantics.simulatedAccessibilityTraversal()) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    if (!data.hasAction(SemanticsAction.tap)) continue;
    if (flags.isLink || flags.isTextField || flags.isHidden) continue;
    final label = '${data.label} ${data.tooltip}'.trim();
    expect(label, isNotEmpty, reason: '$view: $node has no label');
    expect(node.rect.width, greaterThanOrEqualTo(40), reason: '$view: $label');
    expect(node.rect.height, greaterThanOrEqualTo(40), reason: '$view: $label');
  }
}

/// Opens each view and state, and calls [check] in each one.
Future<void> _visitDemo(
  WidgetTester tester,
  void Function(String view) check,
) async {
  check('stack');
  await tester.longPress(_mic);
  await _settle(tester);
  check('reply sheet that records');
  await _tapTooltip(tester, 'Stop recording');
  await _tapText(tester, 'POLISH INTO EMAIL');
  expect(find.text('POLISHED LOCALLY'), findsOneWidget);
  check('reply sheet with a draft');
  await _tapText(tester, 'CANCEL');

  await _tapTooltip(tester, 'Saved for later');
  check('empty Saved view');
  await _tapText(tester, 'LIST');
  check('List');
  await tester.enterText(find.byType(TextField), 'zzz');
  await _settle(tester);
  check('List without a match');
  await _tapText(tester, 'CLEAR SEARCH');
  await tester.drag(find.byType(ListView).first, const Offset(0, 900));
  await _settle(tester);
  await _tap(tester, find.text('SELECT ALL').first);
  check('List with a selection');
  await _tapText(tester, 'LATER');
  check('Inbox Zero with a toast');
  await _tapTooltip(tester, 'Saved for later, 12');
  check('Saved view');
  await _endToast(tester);
}

Future<void> _visitGmail(
  WidgetTester tester,
  _FakeGmail service,
  void Function(String view) check,
) async {
  check('first start');
  final signIn = service.signInGate = Completer<void>();
  await _tapText(tester, 'Connect Gmail');
  check('settings that connect');
  final firstPage = service.fetchGate = Completer<void>();
  signIn.complete();
  await _settle(tester);
  expect(find.byType(SiftorLoadingView), findsOneWidget);
  check('loading view');
  service
    ..pages = 4
    ..fetchGate = null;
  firstPage.complete();
  await _settle(tester);
  await _endToast(tester);

  await _tapTooltip(tester, 'Privacy and Gmail settings');
  await tester.ensureVisible(find.text('DISCONNECT GMAIL'));
  await _settle(tester);
  check('settings with Gmail');
  await _tapTooltip(tester, 'Close');

  await _tapTooltip(tester, 'Unsubscribe / Mute sender');
  expect(find.text('UNSUB LINK'), findsOneWidget);
  check('toast with two buttons');
  await _endToast(tester);

  await _tap(tester, find.byIcon(Icons.reply_rounded));
  await tester.enterText(find.byType(TextField).first, 'long text ' * 60);
  await _settle(tester);
  await _tapText(tester, 'SEND REPLY');
  check('send dialog');
  await _tapText(tester, 'CANCEL');
  await _endToast(tester);

  final morePages = service.fetchGate = Completer<void>();
  await _tapText(tester, 'LIST');
  await _tap(tester, find.text('SELECT ALL').first);
  for (final action in ['DONE', 'TRASH', 'UNSUB']) {
    await _tapText(tester, action);
    check('$action dialog');
    await _tapText(tester, 'CANCEL');
  }
  await _tapTooltip(tester, 'Clear selection');
  // The list knows its full height only after it shows the last email. Each
  // drag can thus go too far, and the list moves back.
  for (var i = 0; i < 4; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
    await _settle(tester);
  }
  expect(find.text('LOADING MORE FROM GMAIL...'), findsOneWidget);
  check('List that loads more');
  morePages.complete();
  await _endToast(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  group('Back button', () {
    testWidgets('returns to the stack before it closes the app',
        (tester) async {
      await _pumpHome(tester);
      await _tapText(tester, 'LIST');
      expect(await _pressBack(tester), isTrue);
      expect(find.byType(SwipeCardDeck), findsOneWidget);

      await _tapTooltip(tester, 'Saved for later');
      expect(find.byType(SavedLaterView), findsOneWidget);
      expect(await _pressBack(tester), isTrue);
      expect(find.byType(SwipeCardDeck), findsOneWidget);
    });

    testWidgets('clears the selection first', (tester) async {
      await _pumpHome(tester);
      await _tapText(tester, 'LIST');
      await _tapText(tester, 'SELECT ALL');
      expect(find.text('12 SELECTED'), findsOneWidget);
      await _pressBack(tester);
      expect(find.text('12 SELECTED'), findsNothing);
      expect(find.byType(SwipeCardDeck), findsNothing);
    });

    testWidgets('closes only the dialog or the sheet on top', (tester) async {
      await _pumpHome(tester);
      await _tapText(tester, 'LIST');
      await _tapTooltip(tester, 'Privacy and Gmail settings');
      await _pressBack(tester);
      expect(find.text('Connect Gmail'), findsNothing);
      expect(find.byType(SwipeCardDeck), findsNothing);

      await _tapText(tester, 'STACK');
      await _tap(tester, _mic);
      expect(await _pressBack(tester), isTrue);
      expect(find.text('SEND REPLY'), findsNothing);
      expect(find.byType(SwipeCardDeck), findsOneWidget);
    });
  });

  group('Undo', () {
    double left(WidgetTester tester, ScoredEmail email) => tester
        .getRect(
          find
              .descendant(
                of: find.byKey(ValueKey(email.id)),
                matching: find.byType(ClipRRect),
              )
              .first,
        )
        .left;

    testWidgets('slides the card back after a visit to the List',
        (tester) async {
      await _pumpHome(tester);
      await _tapTooltip(tester, 'Done · Mark as Read');
      await _tapText(tester, 'LIST');
      await _tapText(tester, 'STACK');
      await tester.tap(find.byTooltip('Undo last swipe'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(left(tester, _demo.first), greaterThan(411));
      await _settle(tester);
      expect(left(tester, _demo.first), closeTo(15, 1));

      // The card does not slide again.
      await _tapText(tester, 'LIST');
      await tester.tap(find.text('STACK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(left(tester, _demo.first), lessThan(40));
      await _endToast(tester);
    });

    testWidgets('slides the card back from Inbox Zero', (tester) async {
      await _pumpHome(tester);
      for (var i = 1; i < _demo.length; i++) {
        await _tapTooltip(tester, 'Done · Mark as Read');
      }
      await _tapTooltip(tester, 'Save for later');
      expect(find.byType(InboxZeroView), findsOneWidget);
      await tester.ensureVisible(find.text('UNDO LAST ACTION'));
      await tester.tap(find.text('UNDO LAST ACTION'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(left(tester, _demo.last), lessThan(-200));
      await _settle(tester);
      expect(left(tester, _demo.last), closeTo(15, 1));
      await _endToast(tester);
    });
  });

  group('reply draft', () {
    testWidgets('a tap outside the sheet keeps the text', (tester) async {
      await _pumpHome(tester);
      await _tap(tester, _mic);
      await tester.enterText(find.byType(TextField).first, 'half a reply');
      await tester.pump();
      await tester.tapAt(const Offset(200, 20));
      await _settle(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Draft kept'), findsOneWidget);
      await _endToast(tester);

      await _tap(tester, _mic);
      expect(find.text('half a reply'), findsOneWidget);
    });

    testWidgets('Cancel deletes the text', (tester) async {
      await _pumpHome(tester);
      await _tap(tester, _mic);
      await tester.enterText(find.byType(TextField).first, 'half a reply');
      await tester.pump();
      await _tapText(tester, 'CANCEL');
      expect(find.textContaining('Draft kept'), findsNothing);
      await _tap(tester, _mic);
      expect(find.text('half a reply'), findsNothing);
    });

    testWidgets('a sent reply leaves no draft', (tester) async {
      await _pumpHome(tester);
      await _tap(tester, _mic);
      // A keyboard marks the word that the user types now. The mark goes away
      // when the sheet closes, and that is also a change of the text field.
      await tester.showKeyboard(find.byType(TextField).first);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'a full reply',
          selection: TextSelection.collapsed(offset: 12),
          composing: TextRange(start: 7, end: 12),
        ),
      );
      await tester.pump();
      await _tapText(tester, 'SEND REPLY');
      expect(find.textContaining('Draft kept'), findsNothing);
      await _tapTooltip(tester, 'Undo last swipe');
      await _tap(tester, _mic);
      expect(find.text('a full reply'), findsNothing);
      await _endToast(tester);
    });

    testWidgets('Cancel in the send dialog keeps the text', (tester) async {
      await _pumpHome(tester, isFirstStart: true);
      await _tapText(tester, 'Connect Gmail');
      await _endToast(tester);
      await _tap(tester, find.byIcon(Icons.reply_rounded));
      await tester.enterText(find.byType(TextField).first, 'see you there');
      await tester.pump();
      await _tapText(tester, 'SEND REPLY');
      await _tapText(tester, 'CANCEL');
      expect(find.textContaining('Draft kept'), findsOneWidget);
      await _endToast(tester);
    });
  });

  group('Saved view', () {
    for (final width in [320.0, 360.0, 384.0, 393.0, 411.0, 600.0]) {
      testWidgets('each row aligns its buttons at $width px', (tester) async {
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 5000);
        for (final scale in [1.0, 1.3, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildSiftorTheme(Brightness.light),
              home: Scaffold(
                body: SavedLaterView(
                  items: _demo,
                  onMoveToStack: (_) {},
                  onArchive: (_) {},
                  onBackToStack: () {},
                ),
              ),
            ),
          );
          await _settle(tester);
          expect(tester.takeException(), isNull);
          final rects = [
            for (var i = 0; i < _demo.length; i++)
              tester.getRect(find.text('DONE').at(i)),
          ];
          for (final rect in rects) {
            expect(rect.right, closeTo(rects.first.right, 0.5));
            expect(rect.right, greaterThan(width - 60));
          }
        }
      });
    }

    testWidgets('the empty view stays above the navigation bar',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 420);
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildSiftorTheme(Brightness.light),
          home: Scaffold(
            body: SavedLaterView(
              items: const [],
              onMoveToStack: (_) {},
              onArchive: (_) {},
              onBackToStack: () {},
            ),
          ),
        ),
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await _settle(tester);
      final button = tester.getRect(find.text('BACK TO CARD STACK'));
      expect(button.bottom, lessThan(420 - 48 - 40));
    });
  });

  group('each view and state', () {
    for (final width in [320.0, 360.0, 411.0]) {
      // Android permits text that is two times the usual size.
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('does not overflow at $width px and $scale', (tester) async {
          void check(String view) =>
              expect(tester.takeException(), isNull, reason: view);
          final size = Size(width, width == 411 ? 914 : 640);

          await _pumpHome(tester, size: size, textScale: scale);
          await _visitDemo(tester, check);

          await tester.pumpWidget(const SizedBox());
          final service = _FakeGmail();
          await _pumpHome(
            tester,
            size: size,
            textScale: scale,
            isFirstStart: true,
            service: service,
          );
          await _visitGmail(tester, service, check);
        });
      }
    }

    testWidgets('has labels and large touch areas', (tester) async {
      final semantics = tester.ensureSemantics();
      // The screen is tall, so that its edge does not cut a control.
      const size = Size(411, 2600);
      await _pumpHome(tester, size: size);
      await _visitDemo(tester, (view) => _expectGoodControls(tester, view));

      await tester.pumpWidget(const SizedBox());
      final service = _FakeGmail();
      await _pumpHome(
        tester,
        size: size,
        isFirstStart: true,
        service: service,
      );
      await _visitGmail(
        tester,
        service,
        (view) {
          // The edge of the screen cuts an email in this state.
          if (view == 'List that loads more') return;
          _expectGoodControls(tester, view);
        },
      );
      semantics.dispose();
    });
  });
}
