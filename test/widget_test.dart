import 'package:flutter_test/flutter_test.dart';
import 'package:siftor_flutter/data/mock_emails.dart';
import 'package:siftor_flutter/logic/email_priority_scorer.dart';

void main() {
  test('EmailPriorityScorer sorts 12 demo emails into 3 Human-First tiers', () {
    final sorted = defaultPriorityScorer.sortInbox(kDemoMockEmails);
    expect(sorted.length, 12);

    // Every tier 1 email must precede tier 2, and tier 2 before tier 3
    for (var i = 1; i < sorted.length; i++) {
      expect(
        sorted[i].priority.tier >= sorted[i - 1].priority.tier,
        isTrue,
        reason:
            '${sorted[i].subject} (T${sorted[i].priority.tier}) appeared after ${sorted[i - 1].subject} (T${sorted[i - 1].priority.tier})',
      );
    }

    // OTP / Login code must be protected as Tier 1 despite no-reply@ sender
    final otp = sorted.firstWhere((e) => e.id == 'em-login-code');
    expect(otp.priority.tier, 1);
    expect(otp.priority.label, 'Urgent');

    // Newsletters & promos must be Tier 3
    final promo = sorted.firstWhere((e) => e.id == 'em-promo-clothing');
    expect(promo.priority.tier, 3);
    final newsletter = sorted.firstWhere((e) => e.id == 'em-newsletter-tech');
    expect(newsletter.priority.tier, 3);
  });
}
