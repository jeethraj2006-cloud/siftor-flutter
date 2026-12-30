import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';

class _ActionTrackingFakeGmail extends GmailService {
  final List<String> events = [];
  bool failStar = false;

  @override
  String? get displayName => 'Test User';

  @override
  Future<String?> trySilentSignIn() async => null;

  @override
  Future<String> signIn() async => 'me@example.com';

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 50,
    String? pageToken,
  }) async {
    return (
      email: 'me@example.com',
      nextPageToken: null,
      messages: [
        GmailService.mapMessageToEmailItem(
          gmail.Message(
            id: 'm1',
            threadId: 't1',
            internalDate: '2000',
            labelIds: ['INBOX', 'UNREAD'],
            snippet: 'First body',
            payload: gmail.MessagePart(
              headers: [
                gmail.MessagePartHeader(
                  name: 'From',
                  value: 'Alice <alice@example.com>',
                ),
                gmail.MessagePartHeader(
                  name: 'Subject',
                  value: 'Alpha Subject',
                ),
              ],
            ),
          ),
        ),
        GmailService.mapMessageToEmailItem(
          gmail.Message(
            id: 'm2',
            threadId: 't2',
            internalDate: '1000',
            labelIds: ['INBOX', 'STARRED'],
            snippet: 'Second body',
            payload: gmail.MessagePart(
              headers: [
                gmail.MessagePartHeader(
                  name: 'From',
                  value: 'Bob <bob@example.com>',
                ),
                gmail.MessagePartHeader(
                  name: 'Subject',
                  value: 'Beta Subject',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Future<void> markAsRead(String gmailId) async => events.add('read:$gmailId');

  @override
  Future<void> markAsUnread(String gmailId) async =>
      events.add('unread:$gmailId');

  @override
  Future<void> archiveMessage(String gmailId) async =>
      events.add('archive:$gmailId');

  @override
  Future<void> unarchiveMessage(String gmailId) async =>
      events.add('unarchive:$gmailId');

  @override
  Future<void> toggleStar(String gmailId, bool isStarred) async {
    if (failStar) throw const GmailAuthException('star failed');
    events.add('star:$gmailId:$isStarred');
  }

  @override
  Future<void> starAndMarkAsRead(String gmailId) async {
    if (failStar) throw const GmailAuthException('star failed');
    events.add('starRead:$gmailId');
  }

  @override
  Future<void> restoreStarAndReadState(
    String gmailId, {
    required bool wasStarred,
    required bool wasUnread,
  }) async {
    if (failStar) throw const GmailAuthException('star failed');
    events.add('restoreStarRead:$gmailId:s=$wasStarred:u=$wasUnread');
  }

  @override
  Future<void> trashMessage(String gmailId) async =>
      events.add('trash:$gmailId');

  @override
  Future<void> untrashMessage(String gmailId) async =>
      events.add('untrash:$gmailId');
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
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
}

void main() {
  test('mapMessageToEmailItem populates isStarred from STARRED label', () {
    final starred = GmailService.mapMessageToEmailItem(
      gmail.Message(id: 's1', labelIds: ['INBOX', 'STARRED']),
    );
    final normal = GmailService.mapMessageToEmailItem(
      gmail.Message(id: 's2', labelIds: ['INBOX', 'UNREAD']),
    );
    expect(starred.isStarred, isTrue);
    expect(normal.isStarred, isFalse);
  });

  testWidgets('Done marks as read and Undo marks as unread (never archives)',
      (tester) async {
    final service = _ActionTrackingFakeGmail();
    await _openGmail(tester, service);

    expect(find.text('Alpha Subject'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_rounded).last);
    await _settle(tester);

    expect(service.events, ['read:m1']);
    expect(find.text('Beta Subject'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.undo_rounded).first);
    await _settle(tester);

    expect(service.events, ['read:m1', 'unread:m1']);
    expect(find.text('Alpha Subject'), findsOneWidget);
  });

  testWidgets(
      'Swipe down stars & marks as read, advances stack, Undo reverses both, and List star stays interactive',
      (tester) async {
    final service = _ActionTrackingFakeGmail();
    await _openGmail(tester, service);

    // Card header shows deliberate UNSUB button (no duplicate Star/Trash buttons).
    expect(find.byTooltip('Unsubscribe / Mute sender'), findsOneWidget);
    expect(find.byTooltip('Star email'), findsNothing);
    expect(find.byTooltip('Move to Trash'), findsOneWidget); // Bottom bar only

    // Swipe down on the card header -> star & mark as read, advancing to Beta.
    await tester.drag(find.text('Alpha Subject'), const Offset(0, 150));
    await _settle(tester);
    expect(service.events, ['starRead:m1']);
    expect(find.text('Beta Subject'), findsOneWidget);
    expect(find.textContaining('Starred & marked as read'), findsOneWidget);

    // Undo restores Alpha and reverses BOTH star and unread state.
    await tester.tap(find.byIcon(Icons.undo_rounded).first);
    await _settle(tester);
    expect(service.events, [
      'starRead:m1',
      'restoreStarRead:m1:s=false:u=true',
    ]);
    expect(find.text('Alpha Subject'), findsOneWidget);

    // Failed swipe down rolls back card to stack without leaving it starred.
    service.failStar = true;
    await tester.drag(find.text('Alpha Subject'), const Offset(0, 150));
    await _settle(tester);
    expect(find.text('star failed'), findsOneWidget);
    expect(find.text('Alpha Subject'), findsOneWidget);

    // List View keeps Star button interactive (Alpha unstarred, Beta starred).
    service.failStar = false;
    await tester.tap(find.text('LIST'));
    await _settle(tester);
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.star_rounded).first);
    await _settle(tester);
    expect(service.events, [
      'starRead:m1',
      'restoreStarRead:m1:s=false:u=true',
      'star:m2:false',
    ]);
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(2));
  });

  testWidgets('Trash moves email to Gmail Trash and Undo untrashing restores it',
      (tester) async {
    final service = _ActionTrackingFakeGmail();
    await _openGmail(tester, service);

    expect(find.text('Alpha Subject'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settle(tester);

    expect(service.events, ['trash:m1']);
    expect(find.text('Beta Subject'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.undo_rounded).first);
    await _settle(tester);

    expect(service.events, ['trash:m1', 'untrash:m1']);
    expect(find.text('Alpha Subject'), findsOneWidget);
  });

  testWidgets(
      'Safe dry-run mode (Sync off) keeps swipe-down Star and Trash local without Gmail API',
      (tester) async {
    final service = _ActionTrackingFakeGmail();
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'siftor_sync_gmail_v1': false,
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
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    // Swipe down on the card header stars & marks as read locally, advancing to Beta.
    final headerPoint = tester.getTopLeft(find.byTooltip('Unsubscribe / Mute sender')) -
        const Offset(80, 0);
    await tester.dragFrom(headerPoint, const Offset(0, 150));
    await _settle(tester);
    expect(find.text('Beta Subject'), findsOneWidget);
    expect(find.textContaining('Starred & marked as read'), findsOneWidget);

    // Undo brings Alpha back unstarred locally without hitting Gmail API.
    await tester.tap(find.byIcon(Icons.undo_rounded).first);
    await _settle(tester);
    expect(find.text('Alpha Subject'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Icon &&
            w.icon == Icons.star_rounded &&
            w.semanticLabel == 'Starred',
      ),
      findsOneWidget, // Beta only; Alpha reverted
    );

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settle(tester);
    expect(find.textContaining('Moved to Trash'), findsOneWidget);
    expect(service.events, isEmpty);
  });
}
