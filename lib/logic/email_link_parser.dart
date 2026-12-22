import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../models/email_models.dart';

class BodyTextSegment {
  const BodyTextSegment({
    required this.text,
    this.url,
  });

  final String text;
  final String? url;

  bool get isLink => url != null;
}

/// Validates and normalizes an external link to `http`, `https`, or `mailto`.
/// Prepends `https://` for bare `www.` links. Rejects all other schemes.
Uri? normalizeLaunchableUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final candidate = RegExp(r'^www\.', caseSensitive: false).hasMatch(trimmed)
      ? 'https://$trimmed'
      : trimmed;

  final uri = Uri.tryParse(candidate);
  if (uri == null) return null;

  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    return uri.host.isNotEmpty ? uri : null;
  }
  if (scheme == 'mailto') {
    return uri.path.isNotEmpty ? uri : null;
  }
  return null;
}

const Set<String> _ignoredTags = {'script', 'style', 'head', 'noscript'};
const Set<String> _paragraphTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'blockquote',
  'pre',
};
const Set<String> _lineBreakTags = {
  'div',
  'tr',
  'li',
  'table',
  'section',
  'article',
  'header',
  'footer',
};

/// Extracts readable plain text and exact character-range `<a href>` links
/// from an HTML email body in a single normalized pass.
({String text, List<EmailBodyLink> links}) extractHtmlTextAndLinks(
  String rawHtml, {
  int maxLength = 3500,
}) {
  final doc = html_parser.parse(rawHtml);
  final writer = _NormalizedHtmlWriter();

  void walk(dom.Node node) {
    if (node is dom.Text) {
      writer.writeText(node.text);
      return;
    }
    if (node is! dom.Element) return;

    final tag = node.localName?.toLowerCase() ?? '';
    if (_ignoredTags.contains(tag)) return;

    if (tag == 'br') {
      writer.writeNewlines(1);
      return;
    }

    if (tag == 'a') {
      final href = node.attributes['href'];
      final normalized = href == null ? null : normalizeLaunchableUrl(href);
      if (normalized == null) {
        for (final child in node.nodes) {
          walk(child);
        }
        return;
      }
      final rawStart = writer.length;
      for (final child in node.nodes) {
        walk(child);
      }
      final rawEnd = writer.length;
      writer.recordLink(rawStart, rawEnd, normalized.toString());
      return;
    }

    final breakCount = _paragraphTags.contains(tag)
        ? 2
        : _lineBreakTags.contains(tag)
            ? 1
            : 0;
    if (breakCount > 0) writer.writeNewlines(breakCount);
    for (final child in node.nodes) {
      walk(child);
    }
    if (breakCount > 0) writer.writeNewlines(breakCount);
  }

  final root = doc.body ?? doc.documentElement;
  if (root != null) {
    for (final child in root.nodes) {
      walk(child);
    }
  }

  return writer.finish(maxLength: maxLength);
}

class _NormalizedHtmlWriter {
  final StringBuffer _buf = StringBuffer();
  final List<EmailBodyLink> _links = [];
  bool _pendingSpace = false;
  int _pendingNewlines = 0;

  int get length => _buf.length;

  void writeNewlines(int count) {
    if (_buf.isEmpty) return;
    _pendingSpace = false;
    if (count > _pendingNewlines) {
      _pendingNewlines = count > 2 ? 2 : count;
    }
  }

  void writeText(String raw) {
    for (var i = 0; i < raw.length; i++) {
      final ch = raw.codeUnitAt(i);
      final isSpace = ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D || ch == 0x0C;
      if (isSpace) {
        if (_buf.isNotEmpty && _pendingNewlines == 0) {
          _pendingSpace = true;
        }
        continue;
      }
      if (_pendingNewlines > 0) {
        for (var n = 0; n < _pendingNewlines; n++) {
          _buf.writeCharCode(0x0A);
        }
        _pendingNewlines = 0;
        _pendingSpace = false;
      } else if (_pendingSpace) {
        _buf.writeCharCode(0x20);
        _pendingSpace = false;
      }
      _buf.writeCharCode(ch);
    }
  }

  void recordLink(int rawStart, int rawEnd, String url) {
    if (rawEnd <= rawStart) return;
    // Defer whitespace trimming until finish() via buffer inspection.
    _links.add(EmailBodyLink(start: rawStart, end: rawEnd, url: url));
  }

  ({String text, List<EmailBodyLink> links}) finish({required int maxLength}) {
    var text = _buf.toString();
    final trimmed = text.trim();
    if (trimmed.isEmpty) return (text: '', links: const []);

    final leadingOffset = text.indexOf(trimmed);
    text = trimmed;
    final capped = text.length > maxLength ? text.substring(0, maxLength) : text;

    final resultLinks = <EmailBodyLink>[];
    for (final link in _links) {
      var start = link.start - leadingOffset;
      var end = link.end - leadingOffset;
      if (start < 0) start = 0;
      if (end > capped.length) end = capped.length;
      if (end <= start) continue;

      while (start < end && capped.codeUnitAt(start) <= 0x20) {
        start++;
      }
      while (end > start && capped.codeUnitAt(end - 1) <= 0x20) {
        end--;
      }
      if (end > start) {
        resultLinks.add(EmailBodyLink(start: start, end: end, url: link.url));
      }
    }

    return (text: capped, links: resultLinks);
  }
}

final RegExp _rawUrlPattern = RegExp(
  r'((?:https?://|www\.)[^\s<>"{}|\\^`]+|mailto:[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,})',
  caseSensitive: false,
);

const Set<int> _trailingPunctuation = {
  0x2E, // .
  0x2C, // ,
  0x3B, // ;
  0x3A, // :
  0x21, // !
  0x3F, // ?
  0x27, // '
  0x22, // "
  0x3E, // >
  0x5D, // ]
  0x7D, // }
};

int _trimTrailingUrlPunctuation(String text, int start, int end) {
  while (end > start) {
    final code = text.codeUnitAt(end - 1);
    if (_trailingPunctuation.contains(code)) {
      end--;
      continue;
    }
    if (code == 0x29) {
      // Keep ')' if it closes an unmatched '(' inside the URL (e.g., Wikipedia).
      final slice = text.substring(start, end);
      final opens = '('.allMatches(slice).length;
      final closes = ')'.allMatches(slice).length;
      if (closes > opens) {
        end--;
        continue;
      }
    }
    break;
  }
  return end;
}

/// Splits a paragraph of [text] (starting at character [offset] within the
/// full email body) into alternating plain and clickable segments.
///
/// Explicit [htmlLinks] take priority over regex-detected raw URLs when they
/// overlap.
List<BodyTextSegment> parseBodySegments(
  String text, {
  List<EmailBodyLink> htmlLinks = const [],
  int offset = 0,
}) {
  if (text.isEmpty) return const [];

  final spans = <EmailBodyLink>[];

  for (final link in htmlLinks) {
    final localStart = link.start - offset;
    final localEnd = link.end - offset;
    if (localEnd <= 0 || localStart >= text.length) continue;
    final clampedStart = localStart < 0 ? 0 : localStart;
    final clampedEnd = localEnd > text.length ? text.length : localEnd;
    if (clampedEnd > clampedStart && normalizeLaunchableUrl(link.url) != null) {
      spans.add(EmailBodyLink(
        start: clampedStart,
        end: clampedEnd,
        url: normalizeLaunchableUrl(link.url)!.toString(),
      ));
    }
  }

  for (final match in _rawUrlPattern.allMatches(text)) {
    final start = match.start;
    final end = _trimTrailingUrlPunctuation(text, start, match.end);
    if (end <= start) continue;

    final overlapsExisting = spans.any((s) => start < s.end && end > s.start);
    if (overlapsExisting) continue;

    final raw = text.substring(start, end);
    final normalized = normalizeLaunchableUrl(raw);
    if (normalized == null) continue;

    spans.add(EmailBodyLink(
      start: start,
      end: end,
      url: normalized.toString(),
    ));
  }

  if (spans.isEmpty) {
    return [BodyTextSegment(text: text)];
  }

  spans.sort((a, b) => a.start.compareTo(b.start));

  final segments = <BodyTextSegment>[];
  var cursor = 0;
  for (final span in spans) {
    if (span.start < cursor) continue;
    if (span.start > cursor) {
      segments.add(BodyTextSegment(text: text.substring(cursor, span.start)));
    }
    segments.add(BodyTextSegment(
      text: text.substring(span.start, span.end),
      url: span.url,
    ));
    cursor = span.end;
  }
  if (cursor < text.length) {
    segments.add(BodyTextSegment(text: text.substring(cursor)));
  }

  return segments;
}
