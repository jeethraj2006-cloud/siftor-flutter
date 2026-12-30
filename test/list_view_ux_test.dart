import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/list_view_panel.dart';

class _ProgressFakeGmail extends GmailService {
  _ProgressFakeGmail(this.messages);

  final List<EmailItem> messages;

  @override
  bool get isConnected => true;

  @override
  Future<String?> trySilentSignIn() async => 'me@example.com';

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({int maxResults = 50, String? pageToken}) async {
    return (
      email: 'me@example.com',
      messages: pageToken == null ? messages : const <EmailItem>[],
      nextPageToken: null,
    );
  }

  @override
  Future<void> markAsRead(String gmailId) async {}

  @override
  Future<void> markAsUnread(String gmailId) async {}
}

EmailItem _item(int n, {bool isStarred = false}) {
  return GmailService.mapMessageToEmailItem(
    gmail.Message(
      id: 'u$n',
      internalDate: '${100000 - n}',
      labelIds: ['INBOX', 'UNREAD', if (isStarred) 'STARRED'],
      snippet: 'Body text $n',
      payload: gmail.MessagePart(
        headers: [
          gmail.MessagePartHeader(
            name: 'From',
            value: 'Sender $n <sender$n@example.com>',
          ),
          gmail.MessagePartHeader(name: 'Subject', value: 'Subject $n'),
        ],
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets(
      'Empty search state offers CLEAR SEARCH, VIEW STARRED, and BACK TO STACK',
      (tester) async {
    final emails = defaultPriorityScorer.sortInbox([
      _item(1, isStarred: false),
      _item(2, isStarred: true),
    ]);
    var search = 'zzznomatch';
    var backToStackCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSiftorTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListViewPanel(
              emails: emails,
              searchQuery: search,
              onSearchQueryChange: (q) => setState(() => search = q),
              selectedIds: const <String>{},
              onToggleSelect: (_) {},
              onSetSelectedIds: (_) {},
              onClearSelection: () {},
              onOpenInStack: (_) {},
              onBulkAction: (_, _) {},
              onBackToStack: () => backToStackCalls++,
            ),
          ),
        ),
      ),
    );
    await _settle(tester);

    expect(find.text('No emails match your search'), findsOneWidget);
    expect(find.text('CLEAR SEARCH'), findsOneWidget);
    expect(find.text('VIEW STARRED'), findsOneWidget);
    expect(find.text('BACK TO STACK'), findsOneWidget);

    await tester.tap(find.text('VIEW STARRED'));
    await _settle(tester);
    expect(find.text('STARRED ONLY'), findsOneWidget);
    expect(find.text('Subject 2'), findsOneWidget);
    expect(find.text('Subject 1'), findsNothing);

    await tester.tap(find.text('STARRED ONLY'));
    await _settle(tester);
    expect(find.text('Subject 1'), findsOneWidget);
    expect(find.text('Subject 2'), findsOneWidget);

    // Search again to verify BACK TO STACK & CLEAR SEARCH recovery buttons.
    await tester.enterText(find.byType(TextField), 'nope');
    await _settle(tester);
    await tester.tap(find.text('BACK TO STACK'));
    await _settle(tester);
    expect(backToStackCalls, 1);

    await tester.tap(find.text('CLEAR SEARCH'));
    await _settle(tester);
    expect(search, isEmpty);
    expect(find.text('Subject 1'), findsOneWidget);
  });

  testWidgets('List View bottom footer offers LOAD NEXT 50 when hasMore is true',
      (tester) async {
    final emails = defaultPriorityScorer.sortInbox([_item(1)]);
    var loadMoreCalls = 0;
    var backToStackCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSiftorTheme(Brightness.light),
        home: Scaffold(
          body: ListViewPanel(
            emails: emails,
            searchQuery: '',
            onSearchQueryChange: (_) {},
            selectedIds: const <String>{},
            onToggleSelect: (_) {},
            onSetSelectedIds: (_) {},
            onClearSelection: () {},
            onOpenInStack: (_) {},
            onBulkAction: (_, _) {},
            hasMore: true,
            pageSize: 50,
            onLoadMore: () => loadMoreCalls++,
            onBackToStack: () => backToStackCalls++,
          ),
        ),
      ),
    );
    await _settle(tester);

    expect(find.text('MORE UNREAD IN GMAIL'), findsOneWidget);
    await tester.tap(find.text('LOAD NEXT 50'));
    await _settle(tester);
    expect(loadMoreCalls, 1);

    await tester.tap(find.text('BACK TO STACK'));
    await _settle(tester);
    expect(backToStackCalls, 1);
  });

  testWidgets(
      'Session progress persists in Settings and fires 10-cleared win toast once',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'siftor_sync_gmail_v1': true,
      'siftor_privacy_seen_v1': true,
      'hasSeenGestureGuide_me@example.com': true,
      'siftor_muted_senders_v1': ['news@example.com', 'promo@example.com'],
    });

    final service = _ProgressFakeGmail([for (var i = 1; i <= 12; i++) _item(i)]);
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

    for (var i = 0; i < 9; i++) {
      await tester.tap(find.byTooltip('Done · Mark as Read'));
      await _settle(tester);
    }
    expect(find.textContaining('10 cleared — solid session.'), findsNothing);

    // 10th cleared email triggers the milestone toast once.
    await tester.tap(find.byTooltip('Done · Mark as Read'));
    await _settle(tester);
    expect(find.textContaining('10 cleared — solid session.'), findsOneWidget);

    // Undo (10 -> 9) and re-clearing (9 -> 10) must not spam the milestone toast.
    await tester.tap(find.byTooltip('Undo last swipe'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Done · Mark as Read'));
    await _settle(tester);
    expect(find.textContaining('10 cleared — solid session.'), findsNothing);

    // Settings dialog shows the subtle mono stat line.
    await tester.tap(find.byTooltip('Privacy and Gmail settings'));
    await _settle(tester);
    expect(find.text('TODAY: 10 CLEARED · 2 SENDERS MUTED'), findsOneWidget);
  });
}
