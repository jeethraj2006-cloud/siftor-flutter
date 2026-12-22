import '../models/email_models.dart';

/// Pure on-device 3-tier Human-First priority scorer.
/// Zero network calls.
///
/// Tier 1: Priority (Real Humans + Important Transactional Automated)
/// Tier 2: General (Regular updates / unknown non-promotional senders)
/// Tier 3: Low Priority (Newsletters, bulk mail, noreply/updates/notifications, and promotions)
class EmailPriorityScorer {
  const EmailPriorityScorer();

  static const List<String> _urgentKeywords = [
    'otp',
    'verification code',
    'login code',
    'one-time code',
    'password reset',
    'bank alert',
    'security alert',
    'delayed',
    'urgent',
  ];

  /// Phishing emails use these words to create pressure. They do not move an
  /// unfamiliar sender into Tier 1.
  static const List<String> _pressureKeywords = [
    'password reset',
    'bank alert',
    'security alert',
    'urgent',
  ];

  static const List<String> _importantTransactionalKeywords = [
    'flight',
    'boarding pass',
    'confirmation',
    'receipt',
    'appointment',
    'invoice',
    'check-in',
    'itinerary',
  ];

  static const List<String> _lowPrioritySenderTokens = [
    'noreply',
    'no-reply',
    'updates',
    'notifications',
    'newsletter',
    'marketing',
    'promo',
    'promotions',
    'deals',
    'offers',
    'digest',
    'shop',
  ];

  static const List<String> _promoContentKeywords = [
    'sale',
    '% off',
    'deal',
    'unsubscribe',
    'opt out',
    'promo code',
    'limited time',
    'final hours',
  ];

  static final RegExp _shortAlpha = RegExp(r'^[a-zA-Z]+$');
  static final RegExp _startsWithLetter = RegExp(r'^[a-zA-Z]');

  static bool _matchesKeyword(String text, String keyword) {
    if (text.isEmpty) return false;
    if (_shortAlpha.hasMatch(keyword) && keyword.length <= 5) {
      return RegExp('\\b${RegExp.escape(keyword)}\\b', caseSensitive: false)
          .hasMatch(text);
    }
    return text.contains(keyword);
  }

  /// Finds [keyword] at the start of a word, so that "disappointment" does not
  /// match "appointment".
  static bool _mentions(String text, String keyword) {
    if (!_matchesKeyword(text, keyword)) return false;
    return !_startsWithLetter.hasMatch(keyword) ||
        RegExp('\\b${RegExp.escape(keyword)}').hasMatch(text);
  }

  static String? _firstMention(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (_mentions(text, kw)) return kw;
    }
    return null;
  }

  static String? _firstMatch(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (_matchesKeyword(text, kw)) return kw;
    }
    return null;
  }

  static const PriorityResult _mutedResult = PriorityResult(
    tier: 3,
    tierName: 'Low Priority',
    score: 10,
    label: 'Muted',
    tone: PriorityTone.muted,
    reasons: ['You muted this sender'],
  );

  static bool _isFrom(EmailItem email, Set<String> senders) =>
      senders.contains(email.senderEmail.toLowerCase());

  PriorityResult score(EmailItem email, {bool isMuted = false}) {
    if (isMuted) return _mutedResult;
    final reasons = <String>[];
    final sender = email.senderEmail.toLowerCase();
    final subject = email.subject.toLowerCase();
    final body = email.body.toLowerCase();
    final combinedText = '$subject\n$body';

    final matchedUrgent = _firstMention(combinedText, _urgentKeywords);
    final matchedImportant =
        _firstMention(combinedText, _importantTransactionalKeywords);
    final matchedLowSender = _firstMatch(sender, _lowPrioritySenderTokens);
    final matchedPromo = _firstMention(combinedText, _promoContentKeywords);

    final isHuman = email.isKnownContact || email.hasRepliedBefore;
    final matchedPressure = _firstMention(combinedText, _pressureKeywords);
    final matchedAlert = matchedUrgent ?? matchedImportant;

    // The sender controls the email text, so keywords alone are not proof. Bulk
    // mail with an alert keyword goes to Tier 2.
    final isTransactionalAlert = !email.hasUnsubscribeHeader &&
        (email.isTimeSensitive ||
            (email.isSenderAuthenticated &&
                !email.hasBulkHeader &&
                matchedAlert != null &&
                matchedPressure == null));
    final isUnconfirmedAlert = !email.hasUnsubscribeHeader &&
        !isTransactionalAlert &&
        matchedAlert != null;

    final isBulkNoise = email.hasUnsubscribeHeader ||
        email.hasBulkHeader ||
        matchedLowSender != null ||
        matchedPromo != null;

    // Tier 1: Real Humans
    if (isHuman) {
      final String label;
      final PriorityTone tone;
      var scoreValue = 92;

      if (email.hasRepliedBefore) {
        label = 'Replied Before';
        tone = PriorityTone.replied;
        scoreValue = 96;
        reasons.add('Previous reply thread');
      } else {
        label = 'Direct Message';
        tone = PriorityTone.human;
        reasons.add('Known human contact');
      }

      if (email.isKnownContact && email.hasRepliedBefore) {
        scoreValue = 99;
        reasons.add('Known contact');
      }
      if (matchedUrgent != null ||
          matchedImportant != null ||
          email.isTimeSensitive) {
        reasons.add('Time-sensitive details');
      }

      return PriorityResult(
        tier: 1,
        tierName: 'Priority',
        score: scoreValue,
        label: label,
        tone: tone,
        reasons: reasons,
      );
    }

    // Tier 1: Important Automated / Transactional (protected even from noreply@ / notifications@)
    if (isTransactionalAlert) {
      final String label;
      final PriorityTone tone;
      final int scoreValue;

      if (matchedUrgent != null) {
        label = 'Urgent';
        tone = PriorityTone.urgent;
        scoreValue = 90;
        reasons.add('Urgent keyword: "$matchedUrgent"');
      } else {
        label = 'Important';
        tone = PriorityTone.important;
        scoreValue = 84;
        reasons.add(
          matchedImportant != null
              ? 'Transactional keyword: "$matchedImportant"'
              : 'Time-sensitive alert',
        );
      }
      reasons.add('No unsubscribe header (transactional)');

      return PriorityResult(
        tier: 1,
        tierName: 'Priority',
        score: scoreValue,
        label: label,
        tone: tone,
        reasons: reasons,
      );
    }

    // Tier 2: Alert from an unfamiliar sender. Do not promote it, and do not
    // hide it in Tier 3, because it can be genuine.
    if (isUnconfirmedAlert) {
      return PriorityResult(
        tier: 2,
        tierName: 'General',
        score: 55,
        label: 'General',
        tone: PriorityTone.general,
        reasons: [
          'Unfamiliar sender mentions "${matchedPressure ?? matchedAlert}"',
          'Check the sender address',
        ],
      );
    }

    // Tier 3: Low Priority / Noise
    if (isBulkNoise) {
      final looksLikeNewsletter = sender.contains('newsletter') ||
          sender.contains('digest') ||
          subject.contains('issue #') ||
          subject.contains('weekly') ||
          subject.contains('dispatch');

      final looksLikePromo = sender.contains('promo') ||
          sender.contains('marketing') ||
          _matchesKeyword(sender, 'shop') ||
          subject.contains('% off') ||
          _matchesKeyword(subject, 'sale') ||
          _matchesKeyword(subject, 'deal') ||
          _matchesKeyword(subject, 'free');

      final isPromo =
          looksLikePromo || (matchedPromo != null && !looksLikeNewsletter);

      if (email.hasUnsubscribeHeader) {
        reasons.add('Unsubscribe header detected');
      }
      if (email.hasBulkHeader) {
        reasons.add('Bulk mail header detected');
      }
      if (matchedLowSender != null) {
        reasons.add('Sender matches "$matchedLowSender"');
      }
      if (matchedPromo != null) {
        reasons.add('Promo signal: "$matchedPromo"');
      }

      return PriorityResult(
        tier: 3,
        tierName: 'Low Priority',
        score: isPromo ? 18 : 24,
        label: isPromo ? 'Promo' : 'Newsletter',
        tone: isPromo ? PriorityTone.promo : PriorityTone.newsletter,
        reasons: reasons,
      );
    }

    // Tier 2: General
    return const PriorityResult(
      tier: 2,
      tierName: 'General',
      score: 55,
      label: 'General',
      tone: PriorityTone.general,
      reasons: ['Regular update from unknown sender'],
    );
  }

  /// Strict 3-tier sort: Tier 1 -> Tier 2 -> Tier 3, then newest timestamp first.
  /// [mutedSenders] contains addresses in lower case.
  List<ScoredEmail> sortInbox(
    List<EmailItem> emails, {
    Set<String> mutedSenders = const {},
  }) {
    final scored = emails
        .map(
          (email) => ScoredEmail(
            item: email,
            priority: score(email, isMuted: _isFrom(email, mutedSenders)),
          ),
        )
        .toList();
    return sortScoredByTierAndTime(scored);
  }

  /// Scores the emails again whose sender is now muted, or is not muted now.
  /// The order stays the same.
  List<ScoredEmail> applyMutedSenders(
    List<ScoredEmail> emails,
    Set<String> mutedSenders,
  ) =>
      [
        for (final email in emails)
          if (_isFrom(email.item, mutedSenders) == email.isMuted)
            email
          else
            ScoredEmail(
              item: email.item,
              priority: score(email.item, isMuted: !email.isMuted),
            ),
      ];

  static List<ScoredEmail> sortScoredByTierAndTime(List<ScoredEmail> emails) {
    final copy = List<ScoredEmail>.from(emails);
    copy.sort((a, b) {
      if (a.priority.tier != b.priority.tier) {
        return a.priority.tier.compareTo(b.priority.tier);
      }
      return b.receivedAt.compareTo(a.receivedAt);
    });
    return copy;
  }
}

const defaultPriorityScorer = EmailPriorityScorer();
