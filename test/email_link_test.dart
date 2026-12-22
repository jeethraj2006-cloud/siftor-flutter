import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:siftor_flutter/logic/email_link_parser.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/swipe_card_deck.dart';

ScoredEmail _makeScoredEmail({
  required String body,
  String? bodyHtml,
  List<EmailBodyLink> bodyLinks = const [],
}) {
  final item = EmailItem(
    id: 'link-test-1',
    senderName: 'Alex Rivera',
    senderEmail: 'alex@example.com',
    avatarInitials: 'AR',
    avatarColor: const Color(0xFF2E6F4E),
    timestamp: '10:00 AM',
    receivedAt: 1000,
    subject: 'Link test message',
    body: body,
    bodyHtml: bodyHtml,
    bodyLinks: bodyLinks,
    isKnownContact: true,
    hasRepliedBefore: true,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote: '',
  );
  return ScoredEmail(
    item: item,
    priority: defaultPriorityScorer.score(item),
  );
}

void main() {
  group('normalizeLaunchableUrl', () {
    test('accepts http, https, www, and mailto', () {
      expect(
        normalizeLaunchableUrl('https://siftor.app/guide')?.toString(),
        'https://siftor.app/guide',
      );
      expect(
        normalizeLaunchableUrl('http://example.com/a?b=1')?.toString(),
        'http://example.com/a?b=1',
      );
      expect(
        normalizeLaunchableUrl('www.example.com/docs')?.toString(),
        'https://www.example.com/docs',
      );
      expect(
        normalizeLaunchableUrl('mailto:help@example.com')?.toString(),
        'mailto:help@example.com',
      );
    });

    test('rejects unsafe or empty links', () {
      expect(normalizeLaunchableUrl(''), isNull);
      expect(normalizeLaunchableUrl('javascript:alert(1)'), isNull);
      expect(normalizeLaunchableUrl('file:///etc/passwd'), isNull);
      expect(normalizeLaunchableUrl('https://'), isNull);
      expect(normalizeLaunchableUrl('mailto:'), isNull);
    });
  });

  group('parseBodySegments', () {
    test('detects raw URLs and trims trailing sentence punctuation', () {
      const text = 'See https://example.com/page, or www.siftor.app! '
          'Wiki: https://en.wikipedia.org/wiki/Flutter_(software). '
          'Email mailto:hi@example.com.';
      final segments = parseBodySegments(text);
      final links = segments.where((s) => s.isLink).toList();

      expect(links.map((s) => s.text).toList(), [
        'https://example.com/page',
        'www.siftor.app',
        'https://en.wikipedia.org/wiki/Flutter_(software)',
        'mailto:hi@example.com',
      ]);
      expect(links.map((s) => s.url).toList(), [
        'https://example.com/page',
        'https://www.siftor.app',
        'https://en.wikipedia.org/wiki/Flutter_(software)',
        'mailto:hi@example.com',
      ]);
    });

    test('explicit HTML link overrides overlapping raw text URL', () {
      const text = 'Visit https://display.example today';
      final segments = parseBodySegments(
        text,
        htmlLinks: const [
          EmailBodyLink(
            start: 6,
            end: 29,
            url: 'https://real-target.example/path',
          ),
        ],
      );
      final links = segments.where((s) => s.isLink).toList();
      expect(links.length, 1);
      expect(links.single.text, 'https://display.example');
      expect(links.single.url, 'https://real-target.example/path');
    });
  });

  group('extractHtmlTextAndLinks', () {
    test('preserves anchor href offsets across paragraphs and strips scripts',
        () {
      const rawHtml = '''
<html>
  <head><script>alert(1)</script><style>body{color:red}</style></head>
  <body>
    <p>Visit <a href="https://siftor.app/docs">  our docs </a> now.</p>
    <p>Skip <a href="javascript:void(0)">unsafe</a> and see www.example.com.</p>
  </body>
</html>
''';
      final result = extractHtmlTextAndLinks(rawHtml);
      expect(result.text, 'Visit our docs now.\n\nSkip unsafe and see www.example.com.');
      expect(result.links.length, 1);
      final link = result.links.single;
      expect(result.text.substring(link.start, link.end), 'our docs');
      expect(link.url, 'https://siftor.app/docs');
    });

    test('GmailService.mapMessageToEmailItem keeps HTML anchor links', () {
      const htmlBody =
          '<p>Confirm <a href="https://example.com/confirm?id=42">your booking</a>.</p>';
      final msg = gmail.Message(
        id: 'html-1',
        threadId: 'th-1',
        internalDate: '1700000000000',
        labelIds: ['INBOX'],
        payload: gmail.MessagePart(
          mimeType: 'text/html',
          headers: [
            gmail.MessagePartHeader(
              name: 'From',
              value: 'Bookings <hello@example.com>',
            ),
            gmail.MessagePartHeader(
              name: 'Subject',
              value: 'Booking details',
            ),
          ],
          body: gmail.MessagePartBody(
            data: base64Url.encode(utf8.encode(htmlBody)),
          ),
        ),
      );

      final email = GmailService.mapMessageToEmailItem(msg);
      expect(email.body, 'Confirm your booking.');
      expect(email.bodyLinks.length, 1);
      expect(
        email.body.substring(email.bodyLinks.first.start, email.bodyLinks.first.end),
        'your booking',
      );
      expect(email.bodyLinks.first.url, 'https://example.com/confirm?id=42');
    });

    test('truncation keeps link ranges within maxLength bounds', () {
      const htmlBody =
          '<p>Start <a href="https://example.com/long">abcdefghij</a> end</p>';
      final result = extractHtmlTextAndLinks(htmlBody, maxLength: 10);
      expect(result.text.length, 10);
      expect(result.links.length, 1);
      expect(result.links.single.start, 6);
      expect(result.links.single.end, 10);
      expect(result.text.substring(6, 10), 'abcd');
    });
  });

  group('SwipeCardDeck links', () {
    testWidgets('tapping a link opens URL without triggering swipe commit',
        (tester) async {
      final opened = <Uri>[];
      final swiped = <TriageAction>[];

      const body = 'Check our docs now.\n\nOr visit https://example.com/help';
      final card = _makeScoredEmail(
        body: body,
        bodyLinks: const [
          EmailBodyLink(
            start: 6,
            end: 14,
            url: 'https://siftor.app/docs',
          ),
        ],
      );

      for (final brightness in [Brightness.light, Brightness.dark]) {
        opened.clear();
        swiped.clear();

        await tester.pumpWidget(
          MaterialApp(
            theme: buildSiftorTheme(brightness),
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 700,
                child: SwipeCardDeck(
                  cards: [card],
                  pendingExit: null,
                  onSwipeCommit: (_, action) => swiped.add(action),
                  onClearPendingExit: () {},
                  onOpenLink: (uri) async => opened.add(uri),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify link styling matches active theme (Warm Paper / Espresso Dark).
        final expectedColors = brightness == Brightness.light
            ? SiftorColors.light
            : SiftorColors.dark;
        final texts = tester.widgetList<Text>(find.byType(Text));
        final linkSpans = <TextSpan>[];
        for (final t in texts) {
          t.textSpan?.visitChildren((span) {
            if (span is TextSpan && span.recognizer != null) {
              linkSpans.add(span);
            }
            return true;
          });
        }
        expect(linkSpans.length, 2);
        for (final span in linkSpans) {
          expect(span.style?.color, expectedColors.accentText);
          expect(span.style?.decoration, TextDecoration.underline);
        }

        final anchorRange = find.textRange.ofSubstring('our docs');
        await tester.tapOnText(anchorRange);
        await tester.pump();

        expect(opened.map((u) => u.toString()).toList(), ['https://siftor.app/docs']);
        expect(swiped, isEmpty);

        await tester.tapOnText(
          find.textRange.ofSubstring('https://example.com/help'),
        );
        await tester.pump();

        expect(opened.map((u) => u.toString()).toList(), [
          'https://siftor.app/docs',
          'https://example.com/help',
        ]);
        expect(swiped, isEmpty);

        // Horizontal drag across card (starting directly on a link!) still
        // commits swipe and does NOT open the link.
        final linkCenter = tester.getCenter(find.textContaining('our docs'));
        await tester.dragFrom(linkCenter, const Offset(220, 0));
        await tester.pumpAndSettle();
        expect(opened.length, 2);
        expect(
          swiped,
          [TriageAction.done],
          reason: 'drag from linkCenter=$linkCenter did not commit swipe',
        );
      }
    });

    testWidgets(
        'renders rich HTML body with images, paper surface in dark mode, clickable links, and working swipes',
        (tester) async {
      final opened = <Uri>[];
      final swiped = <TriageAction>[];

      // Valid 1x1 transparent PNG encoded as base64 data URI (width/height > 1 so sanitizer keeps it).
      const tinyPng =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      final html = sanitizeEmailHtml(
        '<p><img src="$tinyPng" alt="Logo" width="80" height="24"></p>'
        '<p>Read <a href="https://starterstory.example/issue">the full issue</a> or www.siftor.app.</p>',
      );
      final card = _makeScoredEmail(
        body: 'Fallback plain text for scoring',
        bodyHtml: html,
      );

      for (final brightness in [Brightness.light, Brightness.dark]) {
        opened.clear();
        swiped.clear();

        await tester.pumpWidget(
          MaterialApp(
            theme: buildSiftorTheme(brightness),
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 700,
                child: SwipeCardDeck(
                  cards: [card],
                  pendingExit: null,
                  onSwipeCommit: (_, action) => swiped.add(action),
                  onClearPendingExit: () {},
                  onOpenLink: (uri) async => opened.add(uri),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(HtmlWidget), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);

        // In Dark mode, rich HTML sits on a Warm Paper surface so dark text/logos stay readable.
        if (brightness == Brightness.dark) {
          final paperBox = find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final dec = w.decoration;
            return dec is BoxDecoration &&
                dec.color == SiftorColors.paperOffWhite &&
                dec.borderRadius == BorderRadius.circular(8);
          });
          expect(paperBox, findsOneWidget);
        }

        // Tap HTML <a> link -> opens URL, does NOT swipe.
        await tester.tapOnText(find.textRange.ofSubstring('the full issue'));
        await tester.pump();
        expect(
          opened.map((u) => u.toString()).toList(),
          ['https://starterstory.example/issue'],
        );
        expect(swiped, isEmpty);

        // Tap auto-linkified raw URL inside HTML -> opens URL, does NOT swipe.
        await tester.tapOnText(find.textRange.ofSubstring('www.siftor.app'));
        await tester.pump();
        expect(opened.map((u) => u.toString()).toList(), [
          'https://starterstory.example/issue',
          'https://www.siftor.app',
        ]);
        expect(swiped, isEmpty);

        // Horizontal swipe starting on an HTML link still commits DONE without opening link.
        final linkCenter = tester.getCenter(
          find.textContaining('the full issue', findRichText: true),
        );
        await tester.dragFrom(linkCenter, const Offset(220, 0));
        await tester.pumpAndSettle();
        expect(swiped, [TriageAction.done]);
        expect(opened.length, 2);
      }
    });
  });

  group('sanitizeEmailHtml and HTML MIME preference', () {
    test('strips scripts, event handlers, cid images, tracking pixels, and unsafe hrefs',
        () {
      const dirty = '''
<div>
  <script>alert("xss")</script>
  <iframe src="https://evil.example"></iframe>
  <img src="cid:inline-123" alt="inline">
  <img src="https://track.example/pixel.gif" width="1" height="1">
  <img src="https://cdn.example/logo.png" width="120" height="40" onerror="alert(1)">
  <p onclick="bad()">
    <a href="javascript:alert(1)">Bad link</a>
    <a href="https://good.example/news">Good link</a>
    Visit www.example.com now.
  </p>
</div>
''';
      final clean = sanitizeEmailHtml(dirty);
      expect(clean, isNot(contains('<script')));
      expect(clean, isNot(contains('<iframe')));
      expect(clean, isNot(contains('cid:inline-123')));
      expect(clean, isNot(contains('pixel.gif')));
      expect(clean, isNot(contains('onerror')));
      expect(clean, isNot(contains('onclick')));
      expect(clean, isNot(contains('javascript:')));
      expect(clean, contains('https://cdn.example/logo.png'));
      expect(clean, contains('href="https://good.example/news"'));
      expect(clean, contains('href="https://www.example.com"'));
    });

    test('mapMessageToEmailItem prefers text/html for bodyHtml while preserving text/plain body',
        () {
      const plainText = 'StarterStoryLogo (https://starterstory.example)\nHello founder!';
      const htmlText =
          '<p><img src="https://cdn.example/logo.png" alt="StarterStoryLogo"></p>'
          '<p>Hello <b>founder</b>! Read <a href="https://starterstory.example/post">more</a>.</p>';

      final msg = gmail.Message(
        id: 'alt-1',
        threadId: 'th-alt',
        internalDate: '1700000000000',
        labelIds: ['INBOX'],
        payload: gmail.MessagePart(
          mimeType: 'multipart/alternative',
          headers: [
            gmail.MessagePartHeader(
              name: 'From',
              value: 'Starter Story <news@starterstory.example>',
            ),
            gmail.MessagePartHeader(
              name: 'Subject',
              value: 'Founder case study',
            ),
          ],
          parts: [
            gmail.MessagePart(
              mimeType: 'text/plain',
              body: gmail.MessagePartBody(
                data: base64Url.encode(utf8.encode(plainText)),
              ),
            ),
            gmail.MessagePart(
              mimeType: 'text/html',
              body: gmail.MessagePartBody(
                data: base64Url.encode(utf8.encode(htmlText)),
              ),
            ),
          ],
        ),
      );

      final email = GmailService.mapMessageToEmailItem(msg);
      expect(email.body, plainText);
      expect(email.bodyHtml, isNotNull);
      expect(email.bodyHtml, contains('https://cdn.example/logo.png'));
      expect(email.bodyHtml, contains('href="https://starterstory.example/post"'));
    });

    test('normalizeEmailTables flattens Google Security Alert nested tables and keeps data tables',
        () {
      const googleAlert = '''
<table border="0" cellspacing="0" cellpadding="0" style="padding-bottom:20px;max-width:516px;min-width:220px">
  <tr>
    <td width="8" style="width:8px"></td>
    <td>
      <table border="0" cellspacing="0" cellpadding="0" width="100%" style="border:1px solid #dadce0;border-radius:8px;padding:40px 32px">
        <tr>
          <td style="padding:24px 36px;text-align:center">
            <p>A new sign-in on Android device</p>
            <a href="https://myaccount.google.com/notifications">Check activity</a>
          </td>
        </tr>
      </table>
    </td>
    <td width="8" style="width:8px">&nbsp;</td>
  </tr>
</table>
<table>
  <tr><td>Item</td><td>Qty</td><td>Price</td></tr>
  <tr><td>Coffee</td><td>2</td><td>\$8</td></tr>
</table>
''';
      final normalized = normalizeEmailTables(googleAlert);
      expect(normalized, isNot(contains('max-width:516px')));
      expect(normalized, isNot(contains('min-width:220px')));
      expect(normalized, isNot(contains('width="8"')));
      expect(normalized, isNot(contains('padding:40px 32px')));
      expect(normalized, contains('padding:40px 12px'));
      expect(normalized, contains('padding:24px 12px'));
      expect(normalized, contains('A new sign-in on Android device'));
      expect(normalized, contains('href="https://myaccount.google.com/notifications"'));
      // Genuine 3-column data table remains a <table>.
      expect(normalized, contains('<table>'));
      expect(normalized, contains('Coffee'));
    });
  });

  group('Google Security Alert layout & TEXT/HTML toggle', () {
    testWidgets(
        'renders nested table email across full card width and toggles TEXT/HTML',
        (tester) async {
      final opened = <Uri>[];
      final swiped = <TriageAction>[];

      const alertHtml = '''
<table border="0" cellspacing="0" cellpadding="0" width="100%" style="padding-bottom:20px;max-width:516px;min-width:220px">
  <tbody>
    <tr>
      <td width="8" style="width:8px"></td>
      <td>
        <table border="0" cellspacing="0" cellpadding="0" width="100%" style="border:1px solid #dadce0;border-radius:8px;padding:40px 20px">
          <tbody>
            <tr>
              <td style="padding:20px 32px">
                <p>A new sign-in on your Google Account was detected on Android.</p>
                <p><a href="https://myaccount.google.com/notifications">Check activity</a></p>
              </td>
            </tr>
          </tbody>
        </table>
      </td>
      <td width="8" style="width:8px">&nbsp;</td>
    </tr>
  </tbody>
</table>
''';

      final card = _makeScoredEmail(
        body:
            'A new sign-in on your Google Account was detected on Android.\n\nhttps://myaccount.google.com/notifications',
        bodyHtml: alertHtml,
      );

      for (final brightness in [Brightness.light, Brightness.dark]) {
        opened.clear();
        swiped.clear();

        await tester.pumpWidget(
          MaterialApp(
            theme: buildSiftorTheme(brightness),
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 700,
                child: SwipeCardDeck(
                  cards: [card],
                  pendingExit: null,
                  onSwipeCommit: (_, action) => swiped.add(action),
                  onClearPendingExit: () {},
                  onOpenLink: (uri) async => opened.add(uri),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final rect = tester.getRect(
          find.textContaining('A new sign-in on your Google Account',
              findRichText: true),
        );
        // Full card width (~320px minus small padding), never squeezed to 1-2 chars wide!
        expect(rect.width, greaterThan(200));

        // Clicking link opens externally without swiping.
        await tester.tapOnText(find.textRange.ofSubstring('Check activity'));
        await tester.pump();
        expect(
          opened.map((u) => u.toString()).toList(),
          ['https://myaccount.google.com/notifications'],
        );
        expect(swiped, isEmpty);

        // Toggle to plain TEXT view and back to HTML view.
        await tester.tap(find.text('VIEW TEXT'));
        await tester.pumpAndSettle();
        expect(find.byType(HtmlWidget), findsNothing);
        expect(find.text('VIEW HTML'), findsOneWidget);
        await tester.tapOnText(
          find.textRange.ofSubstring('https://myaccount.google.com/notifications'),
        );
        await tester.pump();
        expect(opened.length, 2);

        await tester.tap(find.text('VIEW HTML'));
        await tester.pumpAndSettle();
        expect(find.byType(HtmlWidget), findsOneWidget);

        // Horizontal swipe on body still commits DONE.
        await tester.dragFrom(rect.center, const Offset(220, 0));
        await tester.pumpAndSettle();
        expect(swiped, [TriageAction.done]);
      }
    });
  });
}
