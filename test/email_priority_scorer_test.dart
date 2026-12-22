import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';
import 'package:siftor_flutter/models/email_models.dart';

EmailItem _email(String subject, {bool bulk = false}) => EmailItem(
      id: 'x',
      senderName: 'Sender',
      senderEmail: 'hello@example.com',
      avatarInitials: 'S',
      avatarColor: const Color(0xFF000000),
      timestamp: '',
      receivedAt: 0,
      subject: subject,
      body: '',
      isKnownContact: false,
      hasRepliedBefore: false,
      hasUnsubscribeHeader: false,
      hasBulkHeader: bulk,
      isSenderAuthenticated: true,
      suggestedVoiceNote: '',
    );

int _tier(String subject, {bool bulk = false}) =>
    defaultPriorityScorer.score(_email(subject, bulk: bulk)).tier;

void main() {
  test('keywords match only at the start of a word', () {
    expect(_tier('Your appointment on Tuesday'), 1);
    expect(_tier('Your receipts'), 1);
    expect(_tier('What a disappointment'), 2);
  });

  test('a muted sender is always Low Priority', () {
    const muted = {'hello@example.com'};
    final email = _email('Your flight');
    final before = defaultPriorityScorer.sortInbox([email]);
    final after =
        defaultPriorityScorer.sortInbox([email], mutedSenders: muted);
    expect(before.single.priority.tier, 1);
    expect(after.single.priority.tier, 3);
    expect(after.single.priority.label, 'Muted');

    // The score follows the list of muted senders in both directions.
    final mutedLater = defaultPriorityScorer.applyMutedSenders(before, muted);
    expect(mutedLater.single.isMuted, isTrue);
    final unmuted = defaultPriorityScorer.applyMutedSenders(after, const {});
    expect(unmuted.single.priority.tier, 1);
  });

  test('bulk mail with an alert keyword is not a priority', () {
    expect(_tier('Flight to Rome'), 1);
    expect(_tier('Flight to Rome', bulk: true), 2);
    expect(_tier('Weekly news', bulk: true), 3);
  });
}
