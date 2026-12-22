import '../models/email_models.dart';

String _extractFirstName(String fullName) {
  final safeName = fullName.trim();
  if (safeName.isEmpty) return 'there';
  if (RegExp(r'^dr\.?\s+', caseSensitive: false).hasMatch(safeName)) {
    final parts = safeName.split(RegExp(r'\s+'));
    return parts.take(2).join(' ');
  }
  final first = safeName.split(RegExp(r'\s+')).first;
  if (first.length < 2) return 'there';
  // Match full words, so that "Claire" does not match "air".
  if (RegExp(
    r'\b(team|alerts|desk|support|club|air|shop|studio|bank|weekly|digest)\b|\bcloud',
    caseSensitive: false,
  ).hasMatch(safeName)) {
    return 'there';
  }
  return first;
}

String _capitalizeSentence(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return '';
  return trimmed[0].toUpperCase() + trimmed.substring(1);
}

String _ensurePunctuation(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return '';
  if (RegExp(r'[.!?]$').hasMatch(trimmed)) return trimmed;
  return '$trimmed.';
}

/// Transforms a rough spoken/typed note into a polite, clear email reply.
/// Runs 100% on-device with deterministic grammar and tone rules.
///
/// [signatureName] is the name of the person who sends the reply. If it is
/// empty, the reply has no sign-off.
String polishNoteIntoEmail(
  String rawNote,
  EmailItem email, {
  String? signatureName,
}) {
  final cleaned = rawNote.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (cleaned.isEmpty) return '';

  final greetingName = _extractFirstName(email.senderName);
  var body = cleaned;

  body = body.replaceFirst(
    RegExp(
      r'^(please\s+)?(tell|let|ask|reply to|message)\s+(her|him|them|him\/her|everyone)\s+(that\s+|know\s+that\s+|know\s+)?',
      caseSensitive: false,
    ),
    '',
  );
  body = body.replaceFirst(
    RegExp(r'^(say|write)\s+(that\s+)?', caseSensitive: false),
    '',
  );
  body = body.replaceFirst(
    RegExp(r'^(just\s+)', caseSensitive: false),
    '',
  );

  body = body
      .replaceAll(RegExp(r'\bi\b'), 'I')
      .replaceAll(RegExp(r"\bi'm\b", caseSensitive: false), "I'm")
      .replaceAll(RegExp(r"\bi'll\b", caseSensitive: false), "I'll")
      .replaceAll(RegExp(r"\bi've\b", caseSensitive: false), "I've")
      .replaceAll(RegExp(r'\bim\b', caseSensitive: false), "I'm")
      .replaceAll(RegExp(r'\bdont\b', caseSensitive: false), "don't")
      .replaceAll(RegExp(r'\bcant\b', caseSensitive: false), "can't")
      .replaceAll(RegExp(r'\bwont\b', caseSensitive: false), "won't")
      .replaceAll(RegExp(r'\bthx\b', caseSensitive: false), 'thanks')
      .replaceAll(RegExp(r'\bpls\b', caseSensitive: false), 'please')
      .replaceAll(RegExp(r'\bprob\b', caseSensitive: false), 'probably')
      .replaceAll(RegExp(r'\btmrw\b', caseSensitive: false), 'tomorrow')
      .replaceAll(RegExp(r'\bmin\b', caseSensitive: false), 'minutes')
      .replaceAll(RegExp(r'\bmins\b', caseSensitive: false), 'minutes')
      .replaceAll(RegExp(r'\bwk\b', caseSensitive: false), 'week')
      .replaceAll(RegExp(r'\bw\/o\b', caseSensitive: false), 'without')
      .replaceAll(RegExp(r'\bw\/(?=\w)', caseSensitive: false), 'with ')
      .replaceAll(RegExp(r'\bw\/(?=\s|$)', caseSensitive: false), 'with')
      // Skip the minutes of a time such as "10:30pm".
      .replaceAllMapped(
        RegExp(r'(?<![:\d])(\d{1,2})\s*(am|pm)\b', caseSensitive: false),
        (m) => '${m[1]}:00 ${m[2]!.toUpperCase()}',
      )
      .replaceAllMapped(
        RegExp(r'(\d{1,2}:\d{2})\s*(am|pm)\b', caseSensitive: false),
        (m) => '${m[1]} ${m[2]!.toUpperCase()}',
      );

  final lower = body.toLowerCase();
  final segments = <String>[];

  if (RegExp(r'^(thanks|thank you|appreciate)', caseSensitive: false)
      .hasMatch(lower)) {
    segments.add('Thanks so much for reaching out.');
  } else if (RegExp(
    r"^(sorry|apologies|can't make|cannot make|won't be able)",
    caseSensitive: false,
  ).hasMatch(lower)) {
    segments.add(
      'Thanks for checking in, and apologies for the change of plans.',
    );
  } else if (RegExp(
    r'^(yes|yeah|yep|sure|sounds good|works for me|count me in)',
    caseSensitive: false,
  ).hasMatch(lower)) {
    segments.add('That sounds great—thanks for organizing this.');
  } else if (RegExp(
    r'free|available|works|meet|tuesday|wednesday|thursday|friday|monday|saturday|sunday|tomorrow',
    caseSensitive: false,
  ).hasMatch(lower)) {
    segments.add('Thanks for reaching out.');
  } else {
    segments.add('Thanks for the note.');
  }

  // Change an opening word only if more text comes after it.
  var polishedCore = body
      .replaceFirst(
        RegExp(r'^(yeah|yep)\b[,.!]?\s*', caseSensitive: false),
        '',
      )
      .replaceFirst(
        RegExp(r'^sure\b[,]?\s+(?=\w)', caseSensitive: false),
        'Sure, ',
      )
      .replaceFirst(
        RegExp(r'^sounds good\b[,]?\s+(?=\w)', caseSensitive: false),
        'That sounds good—',
      )
      .replaceFirst(RegExp(r'^free\s+', caseSensitive: false), "I'm free ")
      .replaceAll(
        RegExp(r'\btell\s+(her|him|them)\b', caseSensitive: false),
        'let you know',
      )
      // Add a subject only at the start, where the note has none.
      .replaceFirst(
        RegExp(r'^will send\b', caseSensitive: false),
        "I'll send",
      )
      .replaceFirst(
        RegExp(r'^need to reschedule\b', caseSensitive: false),
        'I need to reschedule',
      );

  polishedCore = _ensurePunctuation(_capitalizeSentence(polishedCore));

  if (RegExp(r'^(thanks|thank you)', caseSensitive: false)
          .hasMatch(polishedCore) &&
      segments.isNotEmpty) {
    segments[0] = polishedCore;
  } else if (polishedCore.isNotEmpty) {
    segments.add(polishedCore);
  }

  if (RegExp(
    r'free|available|meet|dinner|lunch|coffee|call|time|slot|reschedule|tuesday|wednesday|thursday|friday|monday|saturday|sunday|tomorrow',
    caseSensitive: false,
  ).hasMatch(lower)) {
    segments.add('Does that work on your end?');
  } else if (RegExp(
    r'deck|slides|doc|draft|review|send|update|project|launch|report',
    caseSensitive: false,
  ).hasMatch(lower)) {
    segments.add('Let me know if you need anything else before then.');
  } else {
    segments.add('Looking forward to hearing from you.');
  }

  final signature = signatureName?.trim() ?? '';
  final signOff = signature.isEmpty ? '' : '\n\nBest,\n$signature';
  return 'Hi $greetingName,\n\n${segments.join(' ')}$signOff';
}
