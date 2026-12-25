import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/screens/home_screen.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/connect_gmail_view.dart';
import 'package:siftor_flutter/widgets/gesture_guide_overlay.dart';

class _OnboardingFakeGmail extends GmailService {
  _OnboardingFakeGmail({
    this.silentEmail,
    this.signInEmail = 'alice@example.com',
  });

  String? silentEmail;
  String signInEmail;
  bool connected = false;

  @override
  bool get isConnected => connected;

  @override
  String? get connectedEmail => connected ? signInEmail : null;

  @override
  Future<String?> trySilentSignIn() async {
    if (silentEmail == null) return null;
    connected = true;
    signInEmail = silentEmail!;
    return silentEmail;
  }

  @override
  Future<String> signIn() async {
    connected = true;
    return signInEmail;
  }

  @override
  Future<void> disconnect() async {
    connected = false;
  }

  @override
  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({int maxResults = 50, String? pageToken}) async {
    return (
      email: signInEmail,
      nextPageToken: null,
      messages: [
        GmailService.mapMessageToEmailItem(
          gmail.Message(
            id: 'm1',
            threadId: 't1',
            internalDate: '2000',
            labelIds: ['INBOX', 'UNREAD'],
            snippet: 'Welcome email body',
            payload: gmail.MessagePart(
              headers: [
                gmail.MessagePartHeader(
                  name: 'From',
                  value: 'Sam <sam@example.com>',
                ),
                gmail.MessagePartHeader(
                  name: 'Subject',
                  value: 'Live Gmail Subject',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  GmailService service,
) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSiftorTheme(Brightness.dark),
      home: SiftorHomeScreen(
        isDarkMode: true,
        onToggleTheme: () {},
        gmailService: service,
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets(
      'signed-out launch shows ConnectGmailView with zero Demo Mode options',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = _OnboardingFakeGmail(silentEmail: null);

    await _pumpApp(tester, service);

    expect(find.byType(ConnectGmailView), findsOneWidget);
    expect(find.text('Connect Gmail'), findsOneWidget);
    expect(find.textContaining(RegExp('demo', caseSensitive: false)), findsNothing);
    expect(find.byType(GestureGuideOverlay), findsNothing);

    // Privacy dialog also has no Demo Mode option.
    await tester.tap(find.byTooltip('Privacy and Gmail settings'));
    await _settle(tester);
    expect(find.textContaining(RegExp('demo', caseSensitive: false)), findsNothing);
  });

  testWidgets(
      'previously signed-in session restores silently without Connect Gmail or gesture overlay',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      kConnectedEmailPrefKey: 'returning@example.com',
    });
    final service = _OnboardingFakeGmail(silentEmail: 'returning@example.com');

    await _pumpApp(tester, service);

    expect(find.byType(ConnectGmailView), findsNothing);
    expect(find.byType(GestureGuideOverlay), findsNothing);
    expect(find.text('Live Gmail Subject'), findsOneWidget);
  });

  testWidgets(
      'blurred gesture guide appears strictly once per newly connected account and never auto-dismisses',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = _OnboardingFakeGmail(
      silentEmail: null,
      signInEmail: 'newuser@example.com',
    );

    await _pumpApp(tester, service);
    expect(find.byType(ConnectGmailView), findsOneWidget);

    // First interactive connect -> loads inbox and shows blurred GestureGuideOverlay.
    await tester.tap(find.text('Connect Gmail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(GestureGuideOverlay), findsOneWidget);
    expect(find.text('Swipe Right'), findsOneWidget);
    expect(find.text('Swipe Left'), findsOneWidget);
    expect(find.text('Swipe Down'), findsOneWidget);
    expect(find.text('UNSUB button'), findsOneWidget);
    expect(find.text('Reply button'), findsOneWidget);

    // Must NOT auto-dismiss after waiting.
    await tester.pump(const Duration(seconds: 10));
    expect(find.byType(GestureGuideOverlay), findsOneWidget);

    // Dismiss with "Got it".
    await tester.tap(find.text('Got it'));
    await _settle(tester);
    expect(find.byType(GestureGuideOverlay), findsNothing);
    expect(find.text('Live Gmail Subject'), findsOneWidget);

    // Disconnect and reconnect the SAME account -> guide must NOT reappear.
    await tester.tap(find.byTooltip('Privacy and Gmail settings'));
    await _settle(tester);
    await tester.ensureVisible(find.text('DISCONNECT GMAIL'));
    await tester.tap(find.text('DISCONNECT GMAIL'));
    await _settle(tester);
    await tester.tap(find.text('BACK TO INBOX'));
    await _settle(tester);
    expect(find.byType(ConnectGmailView), findsOneWidget);

    await tester.tap(find.text('Connect Gmail'));
    await _settle(tester);
    expect(find.byType(GestureGuideOverlay), findsNothing);
    expect(find.text('Live Gmail Subject'), findsOneWidget);

    // Disconnect and connect a DIFFERENT brand-new account -> guide appears once!
    service.signInEmail = 'seconduser@example.com';
    await tester.tap(find.byTooltip('Privacy and Gmail settings'));
    await _settle(tester);
    await tester.ensureVisible(find.text('DISCONNECT GMAIL'));
    await tester.tap(find.text('DISCONNECT GMAIL'));
    await _settle(tester);
    await tester.tap(find.text('BACK TO INBOX'));
    await _settle(tester);

    await tester.tap(find.text('Connect Gmail'));
    await _settle(tester);
    expect(find.byType(GestureGuideOverlay), findsOneWidget);

    await tester.tap(find.text('Got it'));
    await _settle(tester);
    expect(find.byType(GestureGuideOverlay), findsNothing);

    // Ensure zero stray timers or exceptions remain.
    unawaited(Future<void>.value());
    expect(tester.takeException(), isNull);
  });
}
