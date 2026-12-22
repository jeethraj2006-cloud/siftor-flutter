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

/// Cuts [text] to at most [maxLength] UTF-16 units. The result never ends with
/// half of a surrogate pair, because Flutter cannot draw a malformed string.
String truncateText(String text, int maxLength) {
  if (text.length <= maxLength) return text;
  if (maxLength <= 0) return '';
  final last = text.codeUnitAt(maxLength - 1);
  final splitsPair = last >= 0xD800 && last <= 0xDBFF;
  return text.substring(0, splitsPair ? maxLength - 1 : maxLength);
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
    final capped = truncateText(text, maxLength);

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

const Set<String> _unsafeHtmlTags = {
  'script',
  'style',
  'head',
  'noscript',
  'iframe',
  'object',
  'embed',
  'applet',
  'form',
  'meta',
  'link',
  'base',
  'title',
};

/// Validates an `<img src>` URL. Allows only `http`, `https`, and `data:image/`.
/// Rejects `cid:` inline attachments, empty values, and all other schemes.
bool isSafeEmailImageSrc(String? rawSrc) {
  if (rawSrc == null) return false;
  final trimmed = rawSrc.trim();
  if (trimmed.isEmpty) return false;
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('data:image/')) return true;
  if (lower.startsWith('cid:')) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

/// Returns true if an `<img>` element has a safe source and is not a tracking
/// pixel. Senders set a tracking pixel to a size of 0 or 1.
bool isDisplayableEmailImage(Map<Object, String> attributes) {
  final pixelSize = RegExp(r'^[01](\.0+)?(px)?$', caseSensitive: false);
  bool isPixel(String name) =>
      pixelSize.hasMatch(attributes[name]?.trim() ?? '');
  return isSafeEmailImageSrc(attributes['src']) &&
      !isPixel('width') &&
      !isPixel('height');
}

const Set<String> _tableTags = {
  'table',
  'tbody',
  'thead',
  'tfoot',
  'tr',
  'td',
  'th',
};

const Set<String> _droppedTableCssProps = {
  'width',
  'min-width',
  'max-width',
  'table-layout',
  'margin-left',
  'margin-right',
};

final RegExp _pxValuePattern =
    RegExp(r'^(-?\d+(?:\.\d+)?)\s*(px|pt|em|rem|%)?$', caseSensitive: false);

String? _capHorizontalLength(String token, {double maxPx = 12}) {
  final t = token.trim();
  if (t.isEmpty) return null;
  final match = _pxValuePattern.firstMatch(t);
  if (match == null) return t;
  final value = double.tryParse(match.group(1)!) ?? 0;
  final unit = (match.group(2) ?? 'px').toLowerCase();
  if (value <= 0) return '0';
  if (unit == '%') {
    return value > 4 ? '4%' : t;
  }
  if (unit == 'em' || unit == 'rem') {
    return value > 0.75 ? '${maxPx.toInt()}px' : t;
  }
  return value > maxPx ? '${maxPx.toInt()}px' : t;
}

String _sanitizeTableInlineStyle(String rawStyle) {
  final kept = <String>[];
  for (final decl in rawStyle.split(';')) {
    final colon = decl.indexOf(':');
    if (colon <= 0) continue;
    final prop = decl.substring(0, colon).trim().toLowerCase();
    final value = decl.substring(colon + 1).trim();
    if (prop.isEmpty || value.isEmpty) continue;
    if (_droppedTableCssProps.contains(prop)) continue;

    if (prop == 'padding-left' || prop == 'padding-right') {
      final capped = _capHorizontalLength(value);
      if (capped != null) kept.add('$prop:$capped');
      continue;
    }

    if (prop == 'padding' || prop == 'margin') {
      final parts = value.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.length == 1) {
        final h = prop == 'margin' ? '0' : (_capHorizontalLength(parts[0]) ?? parts[0]);
        kept.add('$prop:${parts[0]} $h');
      } else if (parts.length == 2) {
        final h = prop == 'margin' ? '0' : (_capHorizontalLength(parts[1]) ?? parts[1]);
        kept.add('$prop:${parts[0]} $h');
      } else if (parts.length == 3) {
        final h = prop == 'margin' ? '0' : (_capHorizontalLength(parts[1]) ?? parts[1]);
        kept.add('$prop:${parts[0]} $h ${parts[2]}');
      } else if (parts.length >= 4) {
        final r = prop == 'margin' ? '0' : (_capHorizontalLength(parts[1]) ?? parts[1]);
        final l = prop == 'margin' ? '0' : (_capHorizontalLength(parts[3]) ?? parts[3]);
        kept.add('$prop:${parts[0]} $r ${parts[2]} $l');
      }
      continue;
    }

    kept.add('$prop:$value');
  }
  return kept.join(';');
}

void _cleanTableElementAttributes(dom.Element el) {
  el.attributes.remove('width');
  el.attributes.remove('min-width');
  el.attributes.remove('max-width');
  final cellPadding = int.tryParse(el.attributes['cellpadding']?.trim() ?? '');
  if (cellPadding != null && cellPadding > 8) {
    el.attributes['cellpadding'] = '8';
  }
  final style = el.attributes['style'];
  if (style != null) {
    final cleaned = _sanitizeTableInlineStyle(style);
    if (cleaned.isEmpty) {
      el.attributes.remove('style');
    } else {
      el.attributes['style'] = cleaned;
    }
  }
}

bool _isEmptySpacerCell(dom.Element cell) {
  if (cell.querySelector('img,a,input,button,svg,hr,br') != null) return false;
  final text = cell.text.replaceAll('\u00A0', ' ').trim();
  return text.isEmpty;
}

dom.Element _cloneAsDiv(
  dom.Element source, {
  bool fullWidth = false,
  bool moveChildren = true,
}) {
  final div = dom.Element.tag('div');
  final style = source.attributes['style'] ?? '';
  final cleaned = _sanitizeTableInlineStyle(style);
  final nextStyle = fullWidth
      ? (cleaned.isEmpty ? 'width:100%' : 'width:100%;$cleaned')
      : cleaned;
  if (nextStyle.isNotEmpty) {
    div.attributes['style'] = nextStyle;
  }
  final align = source.attributes['align']?.trim().toLowerCase();
  if (align == 'center' || align == 'right' || align == 'left') {
    final existing = div.attributes['style'];
    if (existing == null || !existing.contains('text-align')) {
      div.attributes['style'] =
          existing == null ? 'text-align:$align' : '$existing;text-align:$align';
    }
  }
  if (moveChildren) {
    for (final child in List<dom.Node>.from(source.nodes)) {
      div.append(child);
    }
  }
  return div;
}

/// Normalizes HTML email layout tables so nested desktop wrapper tables (like
/// Google Security Alerts) wrap cleanly across mobile card width instead of
/// squeezing text into tiny vertical columns.
String normalizeEmailTables(String html) {
  if (!html.toLowerCase().contains('<table')) return html;
  final doc = html_parser.parseFragment(html);

  // Strip fixed widths and cap huge horizontal padding on all table tags.
  for (final el in doc.querySelectorAll(_tableTags.join(','))) {
    _cleanTableElementAttributes(el);
  }

  // Remove empty spacer <td>/<th> cells in rows that also have real content.
  for (final tr in doc.querySelectorAll('tr')) {
    final cells = tr.children
        .where((e) => e.localName == 'td' || e.localName == 'th')
        .toList();
    if (cells.length <= 1) continue;
    final nonEmpty = cells.where((c) => !_isEmptySpacerCell(c)).toList();
    if (nonEmpty.isEmpty) continue;
    for (final cell in cells) {
      if (_isEmptySpacerCell(cell)) {
        cell.remove();
      }
    }
  }

  // Flatten layout tables bottom-up (single-column, role="presentation", or
  // wrapper tables containing nested tables). Genuine multi-column data tables
  // stay tables with sanitized widths and capped padding.
  final tables = doc.querySelectorAll('table').reversed.toList();
  for (final table in tables) {
    if (table.parent == null) continue;
    final role = (table.attributes['role'] ?? '').trim().toLowerCase();
    final isPresentation = role == 'presentation' || role == 'none';
    final hasNestedTable = table.querySelector('table') != null;

    final rows = table.querySelectorAll('tr');
    var maxCellsInRow = 0;
    for (final tr in rows) {
      final count = tr.children
          .where((e) => e.localName == 'td' || e.localName == 'th')
          .length;
      if (count > maxCellsInRow) maxCellsInRow = count;
    }

    if (!isPresentation && !hasNestedTable && maxCellsInRow > 1) {
      continue;
    }

    final wrapper = _cloneAsDiv(table, fullWidth: true, moveChildren: false);

    for (final section in List<dom.Element>.from(table.children)) {
      final tag = section.localName?.toLowerCase();
      final rowElements = tag == 'tr'
          ? [section]
          : (tag == 'tbody' || tag == 'thead' || tag == 'tfoot')
              ? section.children.where((e) => e.localName == 'tr').toList()
              : <dom.Element>[];

      if (rowElements.isEmpty) {
        wrapper.append(section);
        continue;
      }

      for (final tr in rowElements) {
        final cells = tr.children
            .where((e) => e.localName == 'td' || e.localName == 'th')
            .toList();
        if (cells.isEmpty) continue;
        final rowDiv = _cloneAsDiv(tr, fullWidth: true, moveChildren: false);
        for (final cell in cells) {
          rowDiv.append(_cloneAsDiv(cell, fullWidth: true));
        }
        wrapper.append(rowDiv);
      }
    }

    final parent = table.parent!;
    final idx = parent.nodes.indexOf(table);
    parent.nodes[idx] = wrapper;
  }

  return doc.outerHtml.trim();
}

/// Sanitizes an email HTML body for safe rendering inside `HtmlWidget`:
/// - Strips `<script>`, `<iframe>`, `<object>`, `<embed>`, `<form>`, `<style>`, etc.
/// - Strips inline `on*` event handler attributes.
/// - Validates `<a href>` schemes (removes unsafe `href`s like `javascript:`).
/// - Removes `<img src>` elements with `cid:` or unsafe/empty sources.
/// - Converts raw URLs (`https://`, `http://`, `www.`, `mailto:`) outside `<a>`
///   tags into clickable `<a href>` links.
/// - Flattens nested/single-column layout tables and strips fixed widths /
///   excessive horizontal padding so emails wrap across the full card width.
String sanitizeEmailHtml(String rawHtml, {int maxLength = 250000}) {
  if (rawHtml.trim().isEmpty || rawHtml.length > maxLength) return '';

  final doc = html_parser.parse(rawHtml);

  void sanitizeNode(dom.Node node, {required bool insideAnchor}) {
    if (node is dom.Text && !insideAnchor) {
      final segments = parseBodySegments(node.text);
      if (segments.any((s) => s.isLink)) {
        final parent = node.parent;
        if (parent != null) {
          final index = parent.nodes.indexOf(node);
          if (index >= 0) {
            final replacements = <dom.Node>[];
            for (final seg in segments) {
              if (seg.isLink) {
                final a = dom.Element.tag('a')
                  ..attributes['href'] = seg.url!
                  ..append(dom.Text(seg.text));
                replacements.add(a);
              } else {
                replacements.add(dom.Text(seg.text));
              }
            }
            parent.nodes.removeAt(index);
            parent.nodes.insertAll(index, replacements);
          }
        }
      }
      return;
    }

    if (node is! dom.Element) return;

    final tag = node.localName?.toLowerCase() ?? '';
    if (_unsafeHtmlTags.contains(tag)) {
      node.remove();
      return;
    }

    // Strip all inline event handlers (onclick, onerror, onload, ...).
    final badAttrs = node.attributes.keys
        .where((k) => k is String && k.toLowerCase().startsWith('on'))
        .toList();
    for (final key in badAttrs) {
      node.attributes.remove(key);
    }

    if (tag == 'img' && !isDisplayableEmailImage(node.attributes)) {
      node.remove();
      return;
    }

    var nowInAnchor = insideAnchor;
    if (tag == 'a') {
      nowInAnchor = true;
      final href = node.attributes['href'];
      final normalized = href == null ? null : normalizeLaunchableUrl(href);
      if (normalized == null) {
        node.attributes.remove('href');
      } else {
        node.attributes['href'] = normalized.toString();
      }
    }

    // Iterate over a snapshot because child nodes may be removed or replaced.
    final children = List<dom.Node>.from(node.nodes);
    for (final child in children) {
      sanitizeNode(child, insideAnchor: nowInAnchor);
    }
  }

  final root = doc.body ?? doc.documentElement;
  if (root == null) return '';

  final rootChildren = List<dom.Node>.from(root.nodes);
  for (final child in rootChildren) {
    sanitizeNode(child, insideAnchor: false);
  }

  return normalizeEmailTables(root.innerHtml.trim());
}
