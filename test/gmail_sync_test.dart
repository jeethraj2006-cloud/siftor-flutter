import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/inbox_zero_view.dart';
import 'package:siftor_flutter/widgets/list_view_panel.dart';

/// Email 1 is the newest. Its subject is "Subject 1" and its Gmail ID is "m1".
EmailItem _email(
  int n, {
  bool unread = true,
  String? replyTo,
  String? sender,
}) =>
    GmailService.mapMessageToEmailItem(
      gmail.Message(
        id: 'm$n',
        threadId: 't$n',
        internalDate: '${1000000 - n}',
        labelIds: ['INBOX', if (unread) 'UNREAD'],
        snippet: 'Body $n',
        payload: gmail.MessagePart(
          headers: [
            gmail.MessagePartHeader(
              name: 'From',
              value: 'P$n <${sender ?? 'p$n'}@x.com>',
            ),
            gmail.MessagePartHeader(name: 'Subject', value: 'Subject $n'),
            gmail.MessagePartHeader(name: 'Message-ID', value: '<id$n@x.com>'),
            if (replyTo != null)
              gmail.MessagePartHeader(name: 'Reply-To', value: replyTo),
          ],
        ),
      ),
    );

class _FakeGmail extends GmailService {
  _FakeGmail(this.inbox);

  List<EmailItem> inbox;
  final List<String> events = [];

  /// A request in this map waits for its completer.
  final Map<String, Completer<void>> pending = {};
  final Set<String> failing = {};
  Completer<String?>? silentSignIn;

  /// Supplies later pages. The first page is always [inbox].
  Map<String, ({List<EmailItem> messages, String? next})> pages = {};
  String? firstNext;
  final List<String?> fetched = [];
  int running = 0;
  int maxRunning = 0;
  Map<String, String?>? sentReply;

  Future<void> _request(String event) async {
    running++;
    if (running > maxRunning) maxRunning = running;
    try {
      await (pending[event]?.future ?? Future<void>.value());
      if (failing.contains(event)) throw GmailAuthException('$event failed');
      events.add(event);
    } finally {
      running--;
    }
  }

  @override
  Future<String?> trySilentSignIn() async => silentSignIn?.future;

  @override
  Future<String> signIn() async => 'me@example.com';

  @override
  Future<void> disconnect() => _request('disconnect');

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({int maxResults = 50, String? pageToken}) async {
    fetched.add(pageToken);
    final page = pages[pageToken];
    return (
      email: 'me@example.com',
      messages: page?.messages ?? inbox,
      nextPageToken: page == null ? firstNext : page.next,
    );
  }

  @override
  Future<void> markAsRead(String id) => _request('read:$id');
  @override
  Future<void> markAsUnread(String id) => _request('unread:$id');
  @override
  Future<void> archiveMessage(String id) => _request('archive:$id');
  @override
  Future<void> unarchiveMessage(String id) => _request('unarchive:$id');
  @override
  Future<void> trashMessage(String id) => _request('trash:$id');
  @override
  Future<void> untrashMessage(String id) => _request('untrash:$id');

  @override
  Future<void> sendReply({
    required String to,
    required String subject,
    required String body,
    String? threadId,
    String? messageIdHeader,
    String? referencesHeader,
  }) async {
    await _request('send:$to');
    sentReply = {'body': body, 'messageId': messageIdHeader};
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpHome(
  WidgetTester tester,
  GmailService service, {
  bool isRestart = false,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (isRestart) {
    await tester.pumpWidget(const SizedBox());
  } else {
    SharedPreferences.setMockInitialValues({});
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSiftorTheme(Brightness.light),
      home: SiftorHomeScreen(
        isDarkMode: false,
        onToggleTheme: () {},
        gmailService: service,
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _openGmail(WidgetTester tester, GmailService service) async {
  await _pumpHome(tester, service);
  await tester.tap(find.text('Connect Gmail'));
  await _settle(tester);
  await _endToast(tester);
}

Future<void> _endToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
}

Future<void> _tapIcon(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon).last);
  await _settle(tester);
}

/// The toast can show the same icons, so this finds the buttons by tooltip.
Future<void> _tapButton(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await _settle(tester);
}

Future<void> _done(WidgetTester tester) =>
    _tapButton(tester, 'Done · Mark as Read');
Future<void> _later(WidgetTester tester) => _tapButton(tester, 'Save for later');
Future<void> _undo(WidgetTester tester) =>
    _tapButton(tester, 'Undo last swipe');

/// The subjects in list order.
List<String> _listed(WidgetTester tester) => tester
    .widget<ListViewPanel>(find.byType(ListViewPanel))
    .emails
    .map((e) => e.subject)
    .toList();

Future<void> _openList(WidgetTester tester) async {
  await tester.tap(find.text('LIST'));
  await _settle(tester);
}

Future<void> _sendReply(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.reply_rounded));
  await _settle(tester);
  await tester.enterText(find.byType(TextField).first, 'see you at noon');
  await tester.pump();
  await tester.tap(find.text('SEND REPLY'));
  await _settle(tester);
}

void main() {
  testWidgets('a failed swipe does not bring back a later swipe',
      (tester) async {
    final service = _FakeGmail([for (var i = 1; i <= 4; i++) _email(i)]);
    await _openGmail(tester, service);
    final first = service.pending['read:m1'] = Completer<void>();
    service.failing.add('read:m1');

    await _done(tester); // m1 waits for Gmail.
    await _done(tester); // m2 succeeds.
    first.complete();
    await _settle(tester);

    expect(service.events, ['read:m2']);
    expect(find.text('read:m1 failed'), findsOneWidget);
    await _openList(tester);
    expect(_listed(tester), ['Subject 1', 'Subject 3', 'Subject 4']);
    await _endToast(tester);
  });

  testWidgets('a bulk action keeps the changes that Gmail accepted',
      (tester) async {
    final service = _FakeGmail([for (var i = 1; i <= 20; i++) _email(i)])
      ..failing.addAll(['trash:m3', 'trash:m9']);
    await _openGmail(tester, service);
    await _openList(tester);
    await tester.tap(find.text('SELECT ALL').first);
    await _settle(tester);
    await tester.tap(find.text('TRASH'));
    await _settle(tester);
    await tester.tap(find.text('MOVE TO TRASH'));
    await _settle(tester);

    expect(service.events.length, 18);
    expect(service.maxRunning, lessThanOrEqualTo(6));
    expect(_listed(tester), ['Subject 3', 'Subject 9']);
    expect(find.textContaining('2 of 20 emails did not change'), findsOneWidget);

    // Undo restores only the emails that moved.
    await tester.tap(find.text('STACK'));
    await _settle(tester);
    await _undo(tester);
    expect(service.events.where((e) => e.startsWith('untrash')).length, 18);
    await _openList(tester);
    expect(_listed(tester), [for (var i = 1; i <= 20; i++) 'Subject $i']);
    await _endToast(tester);
  });

  testWidgets('Undo of Done keeps an email read if it was read before',
      (tester) async {
    final service = _FakeGmail([_email(1, unread: false), _email(2)]);
    await _openGmail(tester, service);
    await _done(tester);
    await _undo(tester);
    expect(service.events, ['read:m1']);
    expect(find.text('Subject 1'), findsOneWidget);
    await _endToast(tester);
  });

  testWidgets('a double tap on Undo restores only one action', (tester) async {
    final service = _FakeGmail([for (var i = 1; i <= 4; i++) _email(i)]);
    await _openGmail(tester, service);
    await _done(tester);
    await _done(tester);
    final undo = service.pending['unread:m2'] = Completer<void>();

    await _undo(tester);
    await _undo(tester);
    undo.complete();
    await _settle(tester);
    expect(service.events, ['read:m1', 'read:m2', 'unread:m2']);

    // The first action is still available.
    await _undo(tester);
    expect(service.events.last, 'unread:m1');
    await _openList(tester);
    expect(_listed(tester), [for (var i = 1; i <= 4; i++) 'Subject $i']);
    await _endToast(tester);
  });

  testWidgets('a muted sender stays in Low Priority after a restart',
      (tester) async {
    final service = _FakeGmail([
      _email(1, sender: 'spam'),
      _email(2, sender: 'spam'),
      _email(3),
    ]);
    await _openGmail(tester, service);
    await _tapButton(tester, 'Unsubscribe / Mute sender');
    // The other email from this sender moves behind the rest of the stack.
    expect(find.text('Subject 3'), findsOneWidget);
    await _endToast(tester);
    await _openList(tester);
    expect(_listed(tester), ['Subject 3', 'Subject 2']);
    expect(find.text('MUTED'), findsOneWidget);

    final restarted = _FakeGmail([_email(4, sender: 'SPAM'), _email(5)])
      ..silentSignIn = (Completer()..complete('me@example.com'));
    await _pumpHome(tester, restarted, isRestart: true);
    await _endToast(tester);
    await _openList(tester);
    expect(_listed(tester), ['Subject 5', 'Subject 4']);

    // The user can unmute the sender in Settings.
    await _tapIcon(tester, Icons.verified_user_outlined);
    expect(find.text('spam@x.com'), findsOneWidget);
    await tester.ensureVisible(find.text('UNMUTE'));
    await tester.tap(find.text('UNMUTE'));
    await _settle(tester);
    expect(find.text('spam@x.com'), findsNothing);
    await tester.ensureVisible(find.text('BACK TO INBOX'));
    await tester.tap(find.text('BACK TO INBOX'));
    await _settle(tester);
    expect(_listed(tester), ['Subject 4', 'Subject 5']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('siftor_muted_senders_v1'), isEmpty);
  });

  testWidgets('a failed Unsub and Undo both remove the mute', (tester) async {
    final service = _FakeGmail([
      _email(1, sender: 'spam'),
      _email(2, sender: 'spam'),
      _email(3),
    ])
      ..failing.add('archive:m1');
    await _openGmail(tester, service);
    final prefs = await SharedPreferences.getInstance();
    List<String>? muted() => prefs.getStringList('siftor_muted_senders_v1');
    const all = ['Subject 1', 'Subject 2', 'Subject 3'];

    await _tapButton(tester, 'Unsubscribe / Mute sender');
    expect(muted(), isEmpty);
    await _openList(tester);
    expect(_listed(tester), all);
    expect(find.text('MUTED'), findsNothing);

    service.failing.clear();
    await tester.tap(find.text('STACK'));
    await _settle(tester);
    await _tapButton(tester, 'Unsubscribe / Mute sender');
    expect(muted(), ['spam@x.com']);
    await _undo(tester);
    expect(muted(), isEmpty);
    await _openList(tester);
    expect(_listed(tester), all);
    expect(find.text('MUTED'), findsNothing);
    await _endToast(tester);
  });

  testWidgets('loads the first page again before Inbox Zero', (tester) async {
    final service = _FakeGmail([_email(1)])
      ..firstNext = 'page-2'
      ..pages = {'page-2': (messages: [_email(3)], next: null)};
    await _openGmail(tester, service);
    // Gmail moved email 2 to the first page after email 1 became read.
    service
      ..inbox = [_email(2), _email(3)]
      ..firstNext = null;
    await _done(tester);
    await _done(tester);
    expect(find.text('Subject 2'), findsOneWidget);
    await _done(tester);
    expect(find.byType(InboxZeroView), findsOneWidget);
    // The last look finds nothing new, so the requests stop.
    final requests = service.fetched.length;
    await _endToast(tester);
    expect(service.fetched.length, requests);
    expect(service.fetched.first, isNull);
  });

  testWidgets('a request that ends after Disconnect does not change Demo Mode',
      (tester) async {
    final service = _FakeGmail([_email(1), _email(2)]);
    await _openGmail(tester, service);
    final request = service.pending['read:m1'] = Completer<void>();
    service.failing.add('read:m1');
    await _done(tester);

    await _tapIcon(tester, Icons.verified_user_outlined);
    await tester.tap(find.text('DISCONNECT GMAIL'));
    await _settle(tester);
    await tester.tap(find.text('BACK TO INBOX'));
    await _settle(tester);
    request.complete();
    await _settle(tester);

    await _openList(tester);
    expect(_listed(tester).length, 12);
    expect(_listed(tester), isNot(contains('Subject 1')));
    await _endToast(tester);
  });

  testWidgets('a swipe during Disconnect does not change Demo Mode',
      (tester) async {
    final service = _FakeGmail([_email(1), _email(2)]);
    await _openGmail(tester, service);
    final disconnect = service.pending['disconnect'] = Completer<void>();
    final request = service.pending['read:m1'] = Completer<void>();
    service.failing.add('read:m1');

    await _tapIcon(tester, Icons.verified_user_outlined);
    await tester.tap(find.text('DISCONNECT GMAIL'));
    await _settle(tester);
    await tester.tap(find.text('BACK TO INBOX'));
    await _settle(tester);
    await _done(tester);
    disconnect.complete();
    await _settle(tester);
    request.complete();
    await _settle(tester);

    await _openList(tester);
    expect(_listed(tester).length, 12);
    expect(_listed(tester), isNot(contains('Subject 1')));
    await _endToast(tester);
  });

  testWidgets('Demo Mode stays if the user selects it during the silent sign-in',
      (tester) async {
    final service = _FakeGmail([_email(1)])..silentSignIn = Completer();
    await _pumpHome(tester, service);
    await tester.tap(find.text('TRY DEMO MODE'));
    await _settle(tester);
    service.silentSignIn!.complete('me@example.com');
    await _settle(tester);
    expect(find.text('Subject 1'), findsNothing);
    expect(find.textContaining(RegExp(r'^\d+ LEFT$')), findsNothing);
    await _openList(tester);
    expect(_listed(tester).length, 12);
    await _endToast(tester);
  });

  testWidgets('a refresh keeps Later and does not return finished emails',
      (tester) async {
    final service = _FakeGmail([_email(1), _email(2)]);
    await _openGmail(tester, service);
    await _done(tester);
    await _later(tester);
    expect(find.byType(InboxZeroView), findsOneWidget);
    await _endToast(tester);

    service.inbox = [_email(0), _email(1), _email(2)];
    await tester.tap(find.text('REFRESH GMAIL INBOX'));
    await _settle(tester);
    expect(find.textContaining(RegExp(r'^\d+ LEFT$')), findsNothing);
    expect(find.text('Subject 0'), findsOneWidget);
    await _later(tester);
    await _endToast(tester);
    expect(find.text('REVIEW 2 SAVED FOR LATER'), findsOneWidget);
  });

  testWidgets('Undo is available after the last card', (tester) async {
    final service = _FakeGmail([_email(1)]);
    await _openGmail(tester, service);
    await _done(tester);
    await _endToast(tester);
    expect(find.byType(InboxZeroView), findsOneWidget);
    await tester.tap(find.text('UNDO LAST ACTION'));
    await _settle(tester);
    expect(find.text('Subject 1'), findsOneWidget);
    await _endToast(tester);
  });

  testWidgets('the confirm dialog shows the text and the Reply-To address',
      (tester) async {
    final service = _FakeGmail([_email(1, replyTo: 'desk@y.com')]);
    await _openGmail(tester, service);
    await _sendReply(tester);
    expect(find.textContaining('To: desk@y.com'), findsOneWidget);
    expect(find.textContaining('The sender, p1@x.com, asks'), findsOneWidget);
    expect(find.textContaining('See you at noon.'), findsOneWidget);
    await tester.tap(find.text('SEND REPLY'));
    await _settle(tester);
    expect(service.events, ['send:desk@y.com', 'archive:m1']);
    expect(service.sentReply!['messageId'], '<id1@x.com>');
    await _endToast(tester);
  });

  testWidgets('a failed or cancelled reply keeps the draft', (tester) async {
    final service = _FakeGmail([_email(1)])..failing.add('send:p1@x.com');
    await _openGmail(tester, service);
    for (final button in ['CANCEL', 'SEND REPLY']) {
      await _sendReply(tester);
      await tester.tap(find.text(button));
      await _settle(tester);
      await _endToast(tester);
      await tester.tap(find.byIcon(Icons.reply_rounded));
      await _settle(tester);
      expect(find.text('EDITABLE DRAFT'), findsOneWidget);
      expect(find.textContaining('See you at noon.'), findsOneWidget);
      await _tapIcon(tester, Icons.close_rounded);
    }
  });

  testWidgets('Undo does not return an email that has a sent reply',
      (tester) async {
    final service = _FakeGmail([_email(1), _email(2)]);
    await _openGmail(tester, service);
    await _later(tester); // m1 goes to Later.
    await tester.tap(find.byIcon(Icons.schedule_rounded).first);
    await _settle(tester);
    await tester.tap(find.text('STACK').last); // m1 goes back to the stack.
    await _settle(tester);
    await _sendReply(tester);
    await tester.tap(find.text('SEND REPLY'));
    await _settle(tester);
    expect(service.events, ['send:p1@x.com', 'archive:m1']);
    await _undo(tester);
    expect(find.text('Subject 1'), findsNothing);
    expect(find.text('Subject 2'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+ LEFT$')), findsNothing);
    await _endToast(tester);
  });

  testWidgets('text in the search field does not load more emails',
      (tester) async {
    var calls = 0;
    var query = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSiftorTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) => ListViewPanel(
              emails: const [],
              searchQuery: query,
              onSearchQueryChange: (q) => setState(() => query = q),
              selectedIds: const {},
              onToggleSelect: (_) {},
              onSetSelectedIds: (_) {},
              onClearSelection: () {},
              onOpenInStack: (_) {},
              onBulkAction: (_, _) {},
              onNearBottom: () => calls++,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'long search text ' * 20);
    await _settle(tester);
    expect(calls, 0);
  });
}
