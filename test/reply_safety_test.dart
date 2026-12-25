import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/data/mock_emails.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/logic/local_reply_polisher.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';

gmail.Message message({
  String from = 'Sam Lee <sam@example.com>',
  String subject = 'Hello',
  String? auth = 'mx.google.com; dmarc=pass (p=NONE) header.from=example.com',
}) =>
    gmail.Message(
      id: 'm1',
      threadId: 't1',
      labelIds: ['INBOX', 'CATEGORY_PERSONAL'],
      snippet: 'Body text',
      payload: gmail.MessagePart(
        headers: [
          if (auth != null)
            gmail.MessagePartHeader(
              name: 'Authentication-Results',
              value: auth,
            ),
          gmail.MessagePartHeader(name: 'From', value: from),
          gmail.MessagePartHeader(name: 'Subject', value: subject),
        ],
      ),
    );

class FakeGmail extends GmailService {
  int sends = 0;
  int archives = 0;
  bool failSend = false;
  bool failArchive = false;
  String? sentBody;

  @override
  String? get displayName => 'Dana Reed';

  @override
  Future<String?> trySilentSignIn() async => null;

  @override
  Future<String> signIn() async => 'me@example.com';

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 50,
    String? pageToken,
  }) async =>
      (
        email: 'me@example.com',
        messages: [GmailService.mapMessageToEmailItem(message())],
        nextPageToken: null,
      );

  @override
  Future<void> sendReply({
    required String to,
    required String subject,
    required String body,
    String? threadId,
    String? messageIdHeader,
    String? referencesHeader,
  }) async {
    if (failSend) throw const GmailAuthException('send failed');
    sends++;
    sentBody = body;
  }

  @override
  Future<void> archiveMessage(String gmailId) async {
    if (failArchive) throw const GmailAuthException('archive failed');
    archives++;
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> openGmail(
  WidgetTester tester,
  FakeGmail service, {
  bool sync = true,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'siftor_sync_gmail_v1': sync,
    'hasSeenGestureGuide_me@example.com': true,
  });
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
  await settle(tester);
  await tester.tap(find.text('Connect Gmail'));
  await settle(tester);
  await tester.pump(const Duration(seconds: 6));
  await settle(tester);
}

Future<void> sendReply(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.reply_rounded));
  await settle(tester);
  await tester.enterText(find.byType(TextField).first, 'sounds good');
  await tester.pump();
  await tester.tap(find.text('SEND REPLY'));
  await settle(tester);
}

class _TwoMessageFakeGmail extends FakeGmail {
  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 50,
    String? pageToken,
  }) async =>
      (
        email: 'me@example.com',
        nextPageToken: null,
        messages: [
          GmailService.mapMessageToEmailItem(
            message(subject: 'First message')..internalDate = '2000',
          ),
          GmailService.mapMessageToEmailItem(
            gmail.Message(
              id: 'm2',
              threadId: 't2',
              internalDate: '1000',
              labelIds: ['INBOX', 'CATEGORY_PERSONAL'],
              snippet: 'Second body',
              payload: gmail.MessagePart(
                headers: [
                  gmail.MessagePartHeader(
                    name: 'Authentication-Results',
                    value: 'mx.google.com; dmarc=pass (p=NONE) header.from=example.com',
                  ),
                  gmail.MessagePartHeader(
                    name: 'From',
                    value: 'Pat <pat@example.com>',
                  ),
                  gmail.MessagePartHeader(
                    name: 'Subject',
                    value: 'Second message',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

void main() {
  group('signature', () {
    final item = kDemoMockEmails[1];
    test('uses the supplied name', () {
      expect(
        polishNoteIntoEmail('sounds good', item, signatureName: 'Dana'),
        endsWith('Best,\nDana'),
      );
    });
    test('has no sign-off without a name', () {
      final text = polishNoteIntoEmail('sounds good', item);
      expect(text, isNot(contains('Best,')));
      expect(text, isNot(contains('Alex')));
    });
  });

  group('sender trust', () {
    ScoredEmail score(gmail.Message m, {bool replied = false}) =>
        defaultPriorityScorer.sortInbox([
          GmailService.mapMessageToEmailItem(m, hasRepliedBefore: replied),
        ]).single;

    test('a stranger in the Personal category is not a known contact', () {
      expect(score(message()).priority.tier, 2);
      expect(score(message(), replied: true).priority.tier, 1);
    });
    test('pressure words do not promote an unfamiliar sender', () {
      for (final s in ['URGENT: act now', 'Password reset required']) {
        final result = score(message(subject: s)).priority;
        expect(result.tier, 2);
        expect(result.reasons, contains('Check the sender address'));
      }
    });
    test('a login code needs an authenticated sender', () {
      final code = message(subject: 'Your login code is 123456');
      expect(score(code).priority.tier, 1);
      final forged = message(subject: 'Your login code is 123456', auth: null);
      expect(score(forged).priority.tier, 2);
    });
    test('rejects DMARC results that the sender can forge', () {
      bool check(String auth) =>
          GmailService.mapMessageToEmailItem(message(auth: auth))
              .isSenderAuthenticated;
      expect(check('mx.google.com; dmarc=pass header.from=example.com'), true);
      expect(check('mx.google.com; dmarc=fail header.from=example.com'), false);
      expect(check('evil.test; dmarc=pass header.from=example.com'), false);
      expect(check('mx.google.com; dmarc=pass header.from=evil.test'), false);
      expect(
        check('mx.google.com; spf=pass '
            'smtp.mailfrom="x; dmarc=pass header.from=example.com"@evil.test'),
        false,
      );
    });
    test('compares complete recipient addresses', () {
      bool has(String to) =>
          GmailService.containsAddress(to, 'chen@harbor.co');
      expect(has('"Chen" <Chen@harbor.co>, b@x.com'), true);
      expect(has('d.chen@harbor.co'), false);
      expect(has('chen@harbor.co.uk'), false);
    });
  });

  group('Gmail replies', () {
    testWidgets('confirms real addresses and signs with the account name',
        (tester) async {
      final service = FakeGmail();
      await openGmail(tester, service);
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
      await sendReply(tester);
      expect(
        find.textContaining('From: me@example.com\nTo: sam@example.com'),
        findsOneWidget,
      );
      expect(service.sends, 0);
      await tester.tap(find.text('SEND REPLY').last);
      await settle(tester);
      expect(service.sends, 1);
      expect(service.archives, 1);
      expect(service.sentBody, endsWith('Best,\nDana Reed'));
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('has no simulated recorder or canned note', (tester) async {
      await openGmail(tester, FakeGmail());
      await tester.tap(find.byIcon(Icons.reply_rounded));
      await settle(tester);
      expect(find.text('USE EXAMPLE'), findsNothing);
      expect(find.text('Tap to dictate a rough note'), findsNothing);
      await tester.tap(find.text('POLISH INTO EMAIL'));
      await tester.pump();
      expect(find.text('EDITABLE DRAFT'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('an archive failure still reports the reply as sent',
        (tester) async {
      final service = FakeGmail()..failArchive = true;
      await openGmail(tester, service);
      await sendReply(tester);
      await tester.tap(find.text('SEND REPLY').last);
      await settle(tester);
      expect(service.sends, 1);
      expect(find.textContaining('Still in your Gmail inbox'), findsOneWidget);
      expect(find.byIcon(Icons.reply_rounded), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a sent Gmail reply cannot be undone back onto the stack',
        (tester) async {
      final service = _TwoMessageFakeGmail();
      await openGmail(tester, service);
      expect(find.text('First message'), findsOneWidget);
      await sendReply(tester);
      await tester.tap(find.text('SEND REPLY').last);
      await settle(tester);
      expect(service.sends, 1);
      expect(find.text('UNDO'), findsNothing);
      expect(find.text('Second message'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.undo_rounded));
      await settle(tester);
      expect(find.text('Second message'), findsOneWidget);
      expect(find.text('First message'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a send failure keeps the email in the stack', (tester) async {
      final service = FakeGmail()..failSend = true;
      await openGmail(tester, service);
      await sendReply(tester);
      await tester.tap(find.text('SEND REPLY').last);
      await settle(tester);
      expect(find.text('send failed'), findsOneWidget);
      expect(service.archives, 0);
      expect(find.byIcon(Icons.reply_rounded), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('does not claim a send while sync is off', (tester) async {
      final service = FakeGmail();
      await openGmail(tester, service, sync: false);
      await tester.tap(find.byIcon(Icons.reply_rounded));
      await settle(tester);
      expect(find.textContaining('Not sent'), findsOneWidget);
      expect(find.text('SEND REPLY'), findsNothing);
      expect(service.sends, 0);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
