import 'package:flutter_test/flutter_test.dart';
import 'package:siftor_flutter/data/mock_emails.dart';
import 'package:siftor_flutter/logic/gmail_service.dart';
import 'package:siftor_flutter/logic/local_reply_polisher.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;

String _polish(String note, {String from = 'Maya Patel'}) => polishNoteIntoEmail(
      note,
      GmailService.mapMessageToEmailItem(
        gmail.Message(
          id: 'm',
          payload: gmail.MessagePart(
            headers: [
              gmail.MessagePartHeader(name: 'From', value: '$from <a@b.co>'),
            ],
          ),
        ),
      ),
    );

void main() {
  test('does not garble common notes', () {
    const expected = {
      'sounds good': 'Sounds good. ',
      'sounds good see you then': 'That sounds good—see you then.',
      'sure': 'Sure. ',
      'sure, see you there': 'Sure, see you there.',
      'surely not': 'Surely not.',
      'free at 10:30pm': "I'm free at 10:30 PM.",
      'free at 3pm': "I'm free at 3:00 PM.",
      'i will send the deck': 'I will send the deck.',
      'will send the deck': "I'll send the deck.",
      'I need to reschedule': 'I need to reschedule.',
      'need to reschedule': 'I need to reschedule.',
      'come w/o the kids': 'Come without the kids.',
      'lunch w/Sam': 'Lunch with Sam.',
    };
    for (final MapEntry(key: note, value: text) in expected.entries) {
      final result = _polish(note);
      expect(result, contains(text), reason: note);
      expect(result, isNot(contains('I I')), reason: note);
    }
    expect(_polish('yeah'), isNot(contains('  ')));
  });

  test('greets people whose names contain a company word', () {
    for (final name in ['Claire Smith', 'Blair Jones', 'Bishop Lee']) {
      expect(_polish('ok', from: name), startsWith('Hi ${name.split(' ').first},'));
    }
    for (final name in ['Cascade Air', 'CloudBox Storage', 'Support Team']) {
      expect(_polish('ok', from: name), startsWith('Hi there,'));
    }
    expect(polishNoteIntoEmail('ok', kDemoMockEmails[1]), startsWith('Hi Maya,'));
  });
}
