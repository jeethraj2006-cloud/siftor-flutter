import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';

EmailItem _metaEmail(int n) {
  return EmailItem(
    id: 'gmail-q$n',
    gmailId: 'q$n',
    threadId: 't-q$n',
    source: DataSourceMode.gmail,
    senderName: 'Sender $n',
    senderEmail: 's$n@example.com',
    avatarInitials: 'S$n',
    avatarColor: const Color(0xFF2E6F4E),
    timestamp: '10:00 AM',
    receivedAt: 20000 - n,
    subject: 'Quota Subject $n',
    body: 'Snippet $n',
    isFullBodyLoaded: false,
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isUnread: true,
    suggestedVoiceNote: '',
  );
}

class _LazyBodyFakeGmail extends GmailService {
  _LazyBodyFakeGmail(this.inbox);

  final List<EmailItem> inbox;
  final List<String> detailCalls = [];
  final Map<String, Completer<ParsedMessageDetail?>> pendingDetails = {};

  @override
  bool get isConnected => true;

  @override
  Future<String?> trySilentSignIn() async => null;

  @override
  Future<String> signIn() async => 'me@example.com';

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({int maxResults = 50, String? pageToken}) async {
    return (
      email: 'me@example.com',
      messages: inbox,
      nextPageToken: null,
    );
  }

  @override
  Future<ParsedMessageDetail?> fetchMessageDetail(String gmailId) async {
    detailCalls.add(gmailId);
    final pending = pendingDetails[gmailId];
    if (pending != null) return pending.future;
    return (
      body: 'Full body loaded for $gmailId',
      bodyHtml: null,
      bodyLinks: const <EmailBodyLink>[],
      attachments: const <EmailAttachment>[],
    );
  }

  @override
  Future<void> markAsRead(String gmailId) async {}

  @override
  Future<void> markAsUnread(String gmailId) async {}

  @override
  Future<void> toggleStar(String gmailId, bool isStarred) async {}

  @override
  Future<void> starAndMarkAsRead(String gmailId) async {}

  @override
  Future<void> restoreStarAndReadState(
    String gmailId, {
    required bool wasStarred,
    required bool wasUnread,
  }) async {}
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets(
      'lazily fetches full bodies for top 5 cards only, preserves star state, and never refetches on Undo or view switch',
      (tester) async {
    final service = _LazyBodyFakeGmail([
      for (var i = 1; i <= 12; i++) _metaEmail(i),
    ]);
    final q1Completer =
        service.pendingDetails['q1'] = Completer<ParsedMessageDetail?>();

    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'siftor_sync_gmail_v1': true,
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
    await _settle(tester);
    await tester.tap(find.text('Connect Gmail'));
    await _settle(tester);

    // Only the top 5 cards were fetched (not all 12!).
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5']);
    // Top card shows snippet + subtle loading indicator while q1 is in flight.
    expect(find.text('Snippet 1'), findsOneWidget);
    expect(find.text('LOADING FULL MESSAGE...'), findsOneWidget);

    // Star & mark read via swipe down advances to q2 and prefetches q6.
    await tester.drag(find.text('Quota Subject 1'), const Offset(0, 150));
    await _settle(tester);
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5', 'q6']);
    expect(find.text('Full body loaded for q2'), findsOneWidget);

    // Undo restores q1 without re-fetching its full body.
    await tester.tap(find.byTooltip('Undo last swipe'));
    await _settle(tester);
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5', 'q6']);
    expect(find.text('Quota Subject 1'), findsOneWidget);

    // Complete q1's full body fetch -> body updates cleanly in place!
    q1Completer.complete((
      body: 'Full body loaded for q1',
      bodyHtml: null,
      bodyLinks: const <EmailBodyLink>[],
      attachments: const <EmailAttachment>[],
    ));
    await _settle(tester);
    expect(find.text('Full body loaded for q1'), findsOneWidget);
    expect(find.text('LOADING FULL MESSAGE...'), findsNothing);

    // Swiping card 1 as Done does not trigger another fetch for q1-q6.
    await tester.tap(find.byTooltip('Done · Mark as Read'));
    await _settle(tester);
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5', 'q6']);
    expect(find.text('Full body loaded for q2'), findsOneWidget);

    // Undo restores card 1 without re-fetching its full body.
    await tester.tap(find.byTooltip('Undo last swipe'));
    await _settle(tester);
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5', 'q6']);
    expect(find.text('Full body loaded for q1'), findsOneWidget);

    // Switching LIST -> STACK never re-fetches already-loaded bodies.
    await tester.tap(find.text('LIST'));
    await _settle(tester);
    await tester.tap(find.text('STACK'));
    await _settle(tester);
    expect(service.detailCalls, ['q1', 'q2', 'q3', 'q4', 'q5', 'q6']);
  });
}
