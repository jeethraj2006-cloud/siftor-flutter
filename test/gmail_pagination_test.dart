import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/inbox_zero_view.dart';
import 'package:siftor_flutter/widgets/list_view_panel.dart';

EmailItem _fakeEmail(
  String id, {
  required String subject,
  required int receivedAt,
  bool isKnown = false,
}) {
  return EmailItem(
    id: id,
    gmailId: id.replaceFirst('gmail-', ''),
    threadId: 't-$id',
    source: DataSourceMode.gmail,
    senderName: 'Sender $id',
    senderEmail: '$id@example.com',
    avatarInitials: 'S',
    avatarColor: const Color(0xFF2E6F4E),
    timestamp: '10:00 AM',
    receivedAt: receivedAt,
    subject: subject,
    body: 'Body for $subject',
    isKnownContact: isKnown,
    hasRepliedBefore: isKnown,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote: '',
  );
}

class _PaginatedFakeGmail extends GmailService {
  _PaginatedFakeGmail({
    required this.onFetch,
  });

  final Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      Function(int maxResults, String? pageToken) onFetch;

  final List<({int maxResults, String? pageToken})> calls = [];

  @override
  String? get displayName => 'Test User';

  @override
  Future<String> signIn() async => 'me@example.com';

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 50,
    String? pageToken,
  }) async {
    calls.add((maxResults: maxResults, pageToken: pageToken));
    return onFetch(maxResults, pageToken);
  }

  @override
  Future<void> archiveMessage(String gmailId) async {}

  @override
  Future<void> markAsRead(String gmailId) async {}

  @override
  Future<void> markAsUnread(String gmailId) async {}
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _openGmail(
  WidgetTester tester,
  GmailService service,
) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'siftor_sync_gmail_v1': true});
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
  await tester
      .tap(
        find
            .textContaining(
              RegExp('(connect|continue|sign in).*(gmail|google)',
                  caseSensitive: false),
            )
            .first,
      );
  await _settle(tester);
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
}

void main() {
  testWidgets(
      'requests 50-email background batches, prefetches at <=20 left, hides LEFT counter, keeps top card, and deduplicates IDs',
      (tester) async {
    final page2Completer = Completer<
        ({String email, List<EmailItem> messages, String? nextPageToken})>();

    final service = _PaginatedFakeGmail(
      onFetch: (maxResults, pageToken) async {
        if (pageToken == null) {
          return (
            email: 'me@example.com',
            nextPageToken: 'page-2',
            messages: [
              for (var i = 1; i <= 16; i++)
                _fakeEmail(
                  'gmail-m$i',
                  subject: 'Page1 Msg $i',
                  receivedAt: 10000 - i,
                ),
            ],
          );
        }
        return page2Completer.future;
      },
    );

    await _openGmail(tester, service);

    // Header must not display any XX LEFT countdown.
    expect(find.textContaining(RegExp(r'^\d+ LEFT$')), findsNothing);

    // 16 <= 20 immediately prefetches page-2 with batch size 50 while showing card 1.
    expect(service.calls, [
      (maxResults: 18, pageToken: null),
      (maxResults: 50, pageToken: 'page-2'),
    ]);
    expect(find.text('Page1 Msg 1'), findsOneWidget);

    // Archive 1 card rapidly while page-2 is still in flight -> does not duplicate fetch.
    await tester.tap(find.byIcon(Icons.check_rounded).last);
    await _settle(tester);
    expect(service.calls.length, 2);
    expect(find.text('Page1 Msg 2'), findsOneWidget);

    // Complete page-2 with a duplicate of m2 and a Tier-1 known-contact email.
    page2Completer.complete((
      email: 'me@example.com',
      nextPageToken: 'page-3',
      messages: [
        _fakeEmail('gmail-m2', subject: 'Page1 Msg 2 DUP', receivedAt: 9998),
        _fakeEmail(
          'gmail-m101',
          subject: 'Page2 Priority Msg',
          receivedAt: 50000,
          isKnown: true,
        ),
      ],
    ));
    await _settle(tester);

    // Remaining cards are still <= 20, so page-3 chains automatically after page-2!
    expect(service.calls.last, (maxResults: 50, pageToken: 'page-3'));

    // Top card stays Page1 Msg 2 (does NOT jump Page2 Priority Msg over it).
    expect(find.text('Page1 Msg 2'), findsOneWidget);
    expect(find.text('Page1 Msg 2 DUP'), findsNothing);

    // Switch to LIST view and verify duplicate was dropped while m101 was appended.
    await tester.tap(find.text('LIST'));
    await _settle(tester);
    expect(find.text('Page2 Priority Msg'), findsOneWidget);
    expect(find.text('Page1 Msg 2 DUP'), findsNothing);
    expect(find.text('Page1 Msg 2'), findsOneWidget);
  });

  testWidgets('does not show Inbox Zero while nextPageToken is still pending',
      (tester) async {
    final page2Completer = Completer<
        ({String email, List<EmailItem> messages, String? nextPageToken})>();

    final service = _PaginatedFakeGmail(
      onFetch: (maxResults, pageToken) async {
        if (pageToken == null) {
          return (
            email: 'me@example.com',
            nextPageToken: 'page-2',
            messages: [
              _fakeEmail('gmail-only', subject: 'Only Msg', receivedAt: 1000),
            ],
          );
        }
        return page2Completer.future;
      },
    );

    await _openGmail(tester, service);

    // 1 email <= 15 triggers prefetch immediately while still displaying the card.
    expect(service.calls.length, 2);
    expect(find.text('Only Msg'), findsOneWidget);

    // Triage the only card while page-2 is still in flight.
    await tester.tap(find.byIcon(Icons.check_rounded).last);
    await _settle(tester);

    expect(find.byType(InboxZeroView), findsNothing);
    expect(find.text('LOADING NEXT BATCH...'), findsOneWidget);

    // Complete page-2 with no more messages and null token -> NOW show Inbox Zero!
    page2Completer.complete((
      email: 'me@example.com',
      messages: <EmailItem>[],
      nextPageToken: null,
    ));
    await _settle(tester);

    expect(find.byType(InboxZeroView), findsOneWidget);
  });

  testWidgets('ListViewPanel triggers onNearBottom when scrolling near end',
      (tester) async {
    var nearBottomCalls = 0;
    final items = defaultPriorityScorer.sortInbox([
      for (var i = 0; i < 30; i++)
        _fakeEmail('gmail-l$i', subject: 'List Item $i', receivedAt: 5000 - i),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSiftorTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 600,
            child: ListViewPanel(
              emails: items,
              searchQuery: '',
              onSearchQueryChange: (_) {},
              selectedIds: const {},
              onToggleSelect: (_) {},
              onSetSelectedIds: (_) {},
              onClearSelection: () {},
              onOpenInStack: (_) {},
              onBulkAction: (_, _) {},
              onNearBottom: () => nearBottomCalls++,
              isLoadingMore: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('LOADING MORE FROM GMAIL...'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    expect(nearBottomCalls, greaterThan(0));
    expect(find.text('LOADING MORE FROM GMAIL...'), findsOneWidget);
  });

  testWidgets(
      'two-stage load renders first 18 immediately and fills remaining 50 in background',
      (tester) async {
    final page2Completer = Completer<
        ({String email, List<EmailItem> messages, String? nextPageToken})>();

    final service = _PaginatedFakeGmail(
      onFetch: (maxResults, pageToken) async {
        if (pageToken == null) {
          return (
            email: 'me@example.com',
            nextPageToken: 'page-2',
            messages: [
              for (var i = 1; i <= 18; i++)
                _fakeEmail(
                  'gmail-s$i',
                  subject: 'Stage1 Msg $i',
                  receivedAt: 20000 - i,
                ),
            ],
          );
        }
        return page2Completer.future;
      },
    );

    await _openGmail(tester, service);

    // Stage 1 returned full 18 -> deck is immediately interactive while Stage 2 runs silently.
    expect(service.calls, [
      (maxResults: 18, pageToken: null),
      (maxResults: 50, pageToken: 'page-2'),
    ]);
    expect(find.text('Stage1 Msg 1'), findsOneWidget);

    page2Completer.complete((
      email: 'me@example.com',
      nextPageToken: null,
      messages: [
        _fakeEmail(
          'gmail-s19',
          subject: 'Stage2 Priority Msg',
          receivedAt: 99999,
          isKnown: true,
        ),
      ],
    ));
    await _settle(tester);

    // Active top card stays Stage1 Msg 1 without jumping.
    expect(find.text('Stage1 Msg 1'), findsOneWidget);
  });
}
