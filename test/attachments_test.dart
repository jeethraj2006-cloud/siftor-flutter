import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:material_ui/material_ui.dart';
import 'package:siftor_flutter/logic/attachment_opener.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/models/email_models.dart';
import 'package:siftor_flutter/theme/siftor_theme.dart';
import 'package:siftor_flutter/widgets/swipe_card_deck.dart';

ScoredEmail _emailWithAttachments() {
  final item = EmailItem(
    id: 'att-email-1',
    gmailId: 'm-att-1',
    source: DataSourceMode.gmail,
    senderName: 'Cascade Air',
    senderEmail: 'trips@cascadeair.example',
    avatarInitials: 'CA',
    avatarColor: const Color(0xFF3B566E),
    timestamp: '9:00 AM',
    receivedAt: 1000,
    subject: 'Your boarding pass',
    body: 'Have a great flight! Details attached below.',
    attachments: const [
      EmailAttachment(
        filename: 'BoardingPass_CA418.pdf',
        mimeType: 'application/pdf',
        size: 151552,
        attachmentId: 'att-pdf-1',
      ),
      EmailAttachment(
        filename: 'gate-map.png',
        mimeType: 'image/png',
        size: 45056,
        attachmentId: 'att-img-2',
        isInline: true,
      ),
    ],
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote: '',
  );
  return ScoredEmail(item: item, priority: defaultPriorityScorer.score(item));
}

void main() {
  test('extractAttachments finds nested PDFs and inline cid images', () {
    final payload = gmail.MessagePart(
      mimeType: 'multipart/mixed',
      parts: [
        gmail.MessagePart(
          mimeType: 'multipart/alternative',
          parts: [
            gmail.MessagePart(
              mimeType: 'text/plain',
              body: gmail.MessagePartBody(data: 'aGVsbG8='),
            ),
            gmail.MessagePart(
              mimeType: 'text/html',
              body: gmail.MessagePartBody(data: 'PHA+aGk8L3A+'),
            ),
          ],
        ),
        gmail.MessagePart(
          mimeType: 'application/pdf',
          filename: 'Invoice_2026.pdf',
          headers: [
            gmail.MessagePartHeader(
              name: 'Content-Disposition',
              value: 'attachment; filename="Invoice_2026.pdf"',
            ),
          ],
          body: gmail.MessagePartBody(
            attachmentId: 'att-1',
            size: 20480,
          ),
        ),
        gmail.MessagePart(
          mimeType: 'image/png',
          headers: [
            gmail.MessagePartHeader(
              name: 'Content-ID',
              value: '<logo-123@example.com>',
            ),
          ],
          body: gmail.MessagePartBody(
            attachmentId: 'att-inline-2',
            size: 4096,
          ),
        ),
      ],
    );

    final extracted = GmailService.extractAttachments(payload);
    expect(extracted.length, 2);

    expect(extracted[0].filename, 'Invoice_2026.pdf');
    expect(extracted[0].mimeType, 'application/pdf');
    expect(extracted[0].size, 20480);
    expect(extracted[0].attachmentId, 'att-1');
    expect(extracted[0].isInline, isFalse);

    expect(extracted[1].filename, 'inline-2.png');
    expect(extracted[1].mimeType, 'image/png');
    expect(extracted[1].contentId, 'logo-123@example.com');
    expect(extracted[1].isInline, isTrue);
  });

  test('sanitizeAttachmentFilename strips path traversal and bad chars', () {
    expect(sanitizeAttachmentFilename('../../etc/passwd'), 'passwd');
    expect(sanitizeAttachmentFilename(r'C:\evil\file:name?.pdf'), 'file_name_.pdf');
    expect(sanitizeAttachmentFilename('..'), 'attachment');
    expect(sanitizeAttachmentFilename('   '), 'attachment');
  });

  test('sanitizeAttachmentFilename shortens a long name and keeps the extension',
      () {
    final name = sanitizeAttachmentFilename('${'long ' * 60}.pdf');
    expect(name.length, lessThanOrEqualTo(80));
    expect(name, endsWith('.pdf'));
  });

  test('clearAttachmentCache deletes the opened attachments', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final temp = await Directory.systemTemp.createTemp('siftor_test');
    addTearDown(() => temp.delete(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => temp.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final cache = Directory('${temp.path}/siftor_attachments');
    await File('${cache.path}/a/file.pdf').create(recursive: true);
    await clearAttachmentCache();
    expect(await cache.exists(), isFalse);
    expect(await temp.exists(), isTrue);
  });

  test('EmailAttachment.formattedSize formats bytes, KB, and MB', () {
    expect(
      const EmailAttachment(
        filename: 'a',
        mimeType: 'text/plain',
        size: 512,
        attachmentId: '1',
      ).formattedSize,
      '512 B',
    );
    expect(
      const EmailAttachment(
        filename: 'b',
        mimeType: 'application/pdf',
        size: 151552,
        attachmentId: '2',
      ).formattedSize,
      '148 KB',
    );
    expect(
      const EmailAttachment(
        filename: 'c',
        mimeType: 'image/png',
        size: 2621440,
        attachmentId: '3',
      ).formattedSize,
      '2.5 MB',
    );
  });

  testWidgets(
      'SwipeCardDeck renders attachment chips, handles tap without swiping, and shows loading spinner',
      (tester) async {
    final opened = <String>[];
    final swiped = <TriageAction>[];
    final card = _emailWithAttachments();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSiftorTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 700,
            child: SwipeCardDeck(
              cards: [card],
              pendingExit: null,
              loadingAttachmentIds: const {'att-img-2'},
              onOpenAttachment: (_, att) async => opened.add(att.attachmentId),
              onSwipeCommit: (_, action) => swiped.add(action),
              onClearPendingExit: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('ATTACHMENTS · 2'), findsOneWidget);
    expect(find.text('BoardingPass_CA418.pdf'), findsOneWidget);
    expect(find.text('148 KB'), findsOneWidget);
    expect(find.text('gate-map.png'), findsOneWidget);
    expect(find.text('44 KB'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.text('BoardingPass_CA418.pdf'));
    await tester.pump();
    expect(opened, ['att-pdf-1']);
    expect(swiped, isEmpty);

    // Loading chip ignores duplicate taps.
    await tester.tap(find.text('gate-map.png'));
    await tester.pump();
    expect(opened, ['att-pdf-1']);

    // Horizontal swipe on body still works cleanly (pump past 240ms exit since spinner animates continuously).
    await tester.drag(find.text('Have a great flight! Details attached below.'), const Offset(220, 0));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(swiped, [TriageAction.done]);
  });
}
