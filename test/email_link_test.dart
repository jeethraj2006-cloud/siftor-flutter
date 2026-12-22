import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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
  });
}
