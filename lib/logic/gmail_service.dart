import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:http/http.dart' as http;

import '../models/email_models.dart';
import 'email_link_parser.dart';

/// Registered Android OAuth 2.0 Client ID in Google Cloud Console:
/// Package name: com.jeeth.siftor
/// Keystore SHA-1: B9:C4:0A:D3:6B:56:08:DB:1D:83:69:47:F2:1F:31:CE:18:9F:E8:81
///
/// On Android, Google Play Services resolves the OAuth client automatically
/// from the matching package name + signing SHA-1 certificate, so this constant
/// is kept here as documentation (never passed as serverClientId).
const String kAndroidOAuthClientId =
    '1009909565046-t704cg538garl2v44vuobgji34vdqgqp.apps.googleusercontent.com';

const String kGmailModifyScope = 'https://www.googleapis.com/auth/gmail.modify';

const List<Color> _kAvatarPalette = [
  Color(0xFF2E6F4E), // sage green
  Color(0xFF3F5E7A), // muted slate blue
  Color(0xFF8C5A3C), // warm walnut
  Color(0xFF5A6B5D), // olive slate
  Color(0xFF9C6A1A), // ochre
  Color(0xFF7D4B3A), // sienna
  Color(0xFF4A5866), // iron blue
  Color(0xFF6B6860), // warm stone
  Color(0xFF9E3424), // brick red
  Color(0xFF3B423D), // deep moss
];

class GmailAuthException implements Exception {
  const GmailAuthException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class _GoogleAuthHttpClient extends http.BaseClient {
  _GoogleAuthHttpClient(this._headers);

  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
  }
}

class GmailService {
  GmailService();

  // Lazily initialized so Web Demo Mode never crashes on missing Web Client ID
  GoogleSignIn? _googleSignIn;

  // Strict in-memory session cache (never written to SharedPreferences or disk)
  GoogleSignInAccount? _account;
  Map<String, String>? _authHeaders;
  final Map<String, bool> _knownContactCache = <String, bool>{};

  bool get isConnected => _account != null && _authHeaders != null;
  String? get connectedEmail => _account?.email;
  String? get displayName => _account?.displayName;

  GoogleSignIn _getOrCreateSignIn() {
    return _googleSignIn ??= GoogleSignIn(
      scopes: const [kGmailModifyScope],
    );
  }

  /// Attempts to restore a previous Google Sign-In session natively without
  /// showing UI or storing tokens locally. Returns null quietly on failure.
  Future<String?> trySilentSignIn() async {
    if (kIsWeb) return null;
    try {
      final signInClient = _getOrCreateSignIn();
      final account = await signInClient.signInSilently();
      if (account == null) return null;
      final headers = await account.authHeaders;
      _account = account;
      _authHeaders = headers;
      return account.email;
    } catch (_) {
      _authHeaders = null;
      _account = null;
      return null;
    }
  }

  Future<String> signIn() async {
    if (kIsWeb) {
      throw const GmailAuthException(
        'Live Gmail sign-in in Web preview requires a Web OAuth Client ID. Use Demo Mode here, or test live Gmail on the Android APK.',
      );
    }
    try {
      final signInClient = _getOrCreateSignIn();
      final account = await signInClient.signIn();
      if (account == null) {
        throw const GmailAuthException(
          'Google sign-in was cancelled before completing.',
        );
      }
      final hasScope = await signInClient.requestScopes(
        const [kGmailModifyScope],
      );
      if (!hasScope) {
        throw const GmailAuthException(
          'Gmail modify permission was denied. Please grant access to triage your inbox.',
        );
      }
      final headers = await account.authHeaders;
      _account = account;
      _authHeaders = headers;
      return account.email;
    } on GmailAuthException {
      rethrow;
    } catch (err) {
      throw GmailAuthException(
        'Google sign-in failed: $err',
      );
    }
  }

  Future<void> disconnect() async {
    _authHeaders = null;
    _account = null;
    _knownContactCache.clear();
    final signInClient = _googleSignIn;
    if (signInClient == null) return;
    try {
      await signInClient.disconnect();
    } catch (_) {
      try {
        await signInClient.signOut();
      } catch (_) {
        // Ignore sign-out errors
      }
    }
  }

  Future<T> _withApi<T>(Future<T> Function(gmail.GmailApi api) run) async {
    final account = _account;
    if (account == null) {
      throw const GmailAuthException(
        'Your Gmail session expired. Please reconnect.',
        statusCode: 401,
      );
    }
    final headers = await account.authHeaders;
    _authHeaders = headers;
    final client = _GoogleAuthHttpClient(headers);
    try {
      final api = gmail.GmailApi(client);
      return await run(api);
    } on gmail.DetailedApiRequestError catch (err) {
      if (err.status == 401) {
        _authHeaders = null;
        _account = null;
        _knownContactCache.clear();
        throw const GmailAuthException(
          'Your Gmail session expired. Please reconnect.',
          statusCode: 401,
        );
      }
      throw GmailAuthException(
        err.message ?? 'Gmail API error (${err.status}).',
        statusCode: err.status,
      );
    } finally {
      client.close();
    }
  }

  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 100,
    String? pageToken,
  }) async {
    if (pageToken == null) {
      _knownContactCache.clear();
    }
    return _withApi((api) async {
      String profileEmail;
      if (pageToken != null && connectedEmail != null) {
        profileEmail = connectedEmail!;
      } else {
        final profile = await api.users.getProfile('me');
        profileEmail = profile.emailAddress ?? connectedEmail ?? 'Gmail';
      }

      final listResp = await api.users.messages.list(
        'me',
        q: 'in:inbox',
        maxResults: maxResults,
        pageToken: pageToken,
      );
      final nextToken =
          (listResp.nextPageToken != null && listResp.nextPageToken!.isNotEmpty)
              ? listResp.nextPageToken
              : null;
      final ids = (listResp.messages ?? const [])
          .map((m) => m.id)
          .whereType<String>()
          .toSet()
          .toList();
      if (ids.isEmpty) {
        return (
          email: profileEmail,
          messages: <EmailItem>[],
          nextPageToken: nextToken,
        );
      }

      final fetchedMessages = <gmail.Message>[];
      const chunkSize = 6;
      for (var i = 0; i < ids.length; i += chunkSize) {
        if (i > 0 && ids.length > 20) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final end = (i + chunkSize < ids.length) ? i + chunkSize : ids.length;
        final chunk = ids.sublist(i, end);
        final fetched = await Future.wait(
          chunk.map(
            (id) => api.users.messages.get('me', id, format: 'full'),
          ),
        );
        fetchedMessages.addAll(fetched);
      }

      final items = fetchedMessages.map(mapMessageToEmailItem).toList();
      final uncachedCandidates = items
          .where(_canBeKnownContact)
          .map((e) => e.senderEmail.toLowerCase())
          .toSet()
          .where((addr) => !_knownContactCache.containsKey(addr))
          .toList();
      for (var i = 0; i < uncachedCandidates.length; i += chunkSize) {
        if (i > 0 && uncachedCandidates.length > chunkSize) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final chunk = uncachedCandidates.skip(i).take(chunkSize).toList();
        final known = await Future.wait(
          chunk.map((address) => _hasWrittenTo(api, address)),
        );
        for (var j = 0; j < chunk.length; j++) {
          _knownContactCache[chunk[j]] = known[j];
        }
      }

      final results = [
        for (var i = 0; i < items.length; i++)
          (_knownContactCache[items[i].senderEmail.toLowerCase()] ?? false) &&
                  _canBeKnownContact(items[i])
              ? mapMessageToEmailItem(
                  fetchedMessages[i],
                  hasRepliedBefore: true,
                )
              : items[i],
      ];
      return (
        email: profileEmail,
        messages: results,
        nextPageToken: nextToken,
      );
    });
  }

  static final RegExp _plainAddress = RegExp(r'^[\w.+\-]+@[\w.\-]+$');
  static final RegExp _automatedAddress = RegExp(
    r'no[-_]?reply|donotreply|newsletter|updates|notifications|digest|marketing|promo|deals|alerts|billing|support',
    caseSensitive: false,
  );

  /// A From address is easy to forge, so an unauthenticated sender cannot be a
  /// known contact.
  static bool _canBeKnownContact(EmailItem item) =>
      item.isSenderAuthenticated &&
      !item.hasUnsubscribeHeader &&
      !item.hasBulkHeader &&
      !_automatedAddress.hasMatch(item.senderEmail) &&
      _plainAddress.hasMatch(item.senderEmail);

  /// Looks in the Sent folder for an email to [address].
  Future<bool> _hasWrittenTo(gmail.GmailApi api, String address) async {
    try {
      final sent = await api.users.messages.list(
        'me',
        q: 'in:sent to:$address',
        maxResults: 3,
      );
      for (final ref in sent.messages ?? const <gmail.Message>[]) {
        final id = ref.id;
        if (id == null) continue;
        final msg = await api.users.messages.get(
          'me',
          id,
          format: 'metadata',
          metadataHeaders: ['To', 'Cc'],
        );
        // Gmail search also returns partial matches. Compare full addresses.
        final headers = msg.payload?.headers;
        final recipients = '${_header(headers, 'To')},${_header(headers, 'Cc')}';
        if (containsAddress(recipients, address)) return true;
      }
      return false;
    } on gmail.DetailedApiRequestError catch (err) {
      if (err.status == 401) rethrow;
      return false;
    } catch (_) {
      return false;
    }
  }

  @visibleForTesting
  static bool containsAddress(String recipients, String address) {
    final target = address.toLowerCase();
    return RegExp(r'[^\s<>,;:"()]+@[^\s<>,;:"()]+')
        .allMatches(recipients)
        .any((m) => m.group(0)!.toLowerCase() == target);
  }

  /// Returns true if Gmail recorded a DMARC pass for the domain of
  /// [senderEmail]. Gmail adds its result above all other headers, so only the
  /// first Authentication-Results header is safe to use.
  @visibleForTesting
  static bool isSenderAuthenticated(
    List<gmail.MessagePartHeader>? headers,
    String senderEmail,
  ) {
    final domain = senderEmail.toLowerCase().split('@').last;
    if (domain.isEmpty) return false;
    // The sender controls quoted text and comments. Remove them first.
    final results = _header(headers, 'Authentication-Results')
        .toLowerCase()
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\([^()]*\)'), '')
        .split(';')
        .map((s) => s.trim())
        .toList();
    if (results.first != 'mx.google.com') return false;
    for (final result in results.skip(1)) {
      if (!RegExp(r'^dmarc=pass(\s|$)').hasMatch(result)) continue;
      final from =
          RegExp(r'\bheader\.from=([\w.\-]+)').firstMatch(result)?.group(1);
      if (from != null && (domain == from || domain.endsWith('.$from'))) {
        return true;
      }
    }
    return false;
  }

  Future<void> archiveMessage(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(removeLabelIds: ['INBOX']),
        'me',
        gmailId,
      );
    });
  }

  Future<void> unarchiveMessage(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(addLabelIds: ['INBOX']),
        'me',
        gmailId,
      );
    });
  }

  Future<void> markAsRead(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(removeLabelIds: ['UNREAD']),
        'me',
        gmailId,
      );
    });
  }

  Future<void> markAsUnread(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(addLabelIds: ['UNREAD']),
        'me',
        gmailId,
      );
    });
  }

  Future<void> toggleStar(String gmailId, bool isStarred) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(
          addLabelIds: isStarred ? const ['STARRED'] : null,
          removeLabelIds: isStarred ? null : const ['STARRED'],
        ),
        'me',
        gmailId,
      );
    });
  }

  Future<void> trashMessage(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.trash('me', gmailId);
    });
  }

  Future<void> untrashMessage(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.untrash('me', gmailId);
    });
  }

  /// Fetches and base64url-decodes a single Gmail attachment's raw bytes.
  Future<Uint8List> fetchAttachmentBytes(
    String messageId,
    String attachmentId,
  ) async {
    return _withApi((api) async {
      final resp = await api.users.messages.attachments.get(
        'me',
        messageId,
        attachmentId,
      );
      final data = resp.data;
      if (data == null || data.isEmpty) {
        throw const GmailAuthException('Attachment data is empty.');
      }
      final normalized = data.replaceAll('-', '+').replaceAll('_', '/');
      final padLen = (4 - (normalized.length % 4)) % 4;
      final padded = normalized + ('=' * padLen);
      return base64.decode(padded);
    });
  }

  /// Recursively inspects Gmail MIME parts to extract downloadable attachments
  /// and inline (`cid:`) images backed by an `attachmentId`.
  @visibleForTesting
  static List<EmailAttachment> extractAttachments(gmail.MessagePart? root) {
    if (root == null) return const [];
    final attachments = <EmailAttachment>[];

    void walk(gmail.MessagePart part) {
      final mime = (part.mimeType ?? '').toLowerCase();
      final attachmentId = part.body?.attachmentId;
      final rawFilename = (part.filename ?? '').trim();
      final headers = part.headers;
      final rawContentId = _header(headers, 'Content-ID').trim();
      final contentId = rawContentId.isEmpty
          ? null
          : rawContentId.replaceAll(RegExp(r'^<|>$'), '').trim();
      final disposition = _header(headers, 'Content-Disposition').toLowerCase();

      final isMultipart = mime.startsWith('multipart/');
      final isBodyText = mime == 'text/plain' || mime == 'text/html';
      final isRealAttachment = attachmentId != null &&
          attachmentId.isNotEmpty &&
          !isMultipart &&
          (rawFilename.isNotEmpty || contentId != null || !isBodyText);

      if (isRealAttachment) {
        final effectiveMime =
            mime.isNotEmpty ? mime : 'application/octet-stream';
        final fallbackExt = switch (effectiveMime) {
          'image/png' => 'png',
          'image/jpeg' => 'jpg',
          'image/gif' => 'gif',
          'image/webp' => 'webp',
          'application/pdf' => 'pdf',
          _ => 'bin',
        };
        final isInline = disposition.startsWith('inline') ||
            (contentId != null && rawFilename.isEmpty);
        final filename = rawFilename.isNotEmpty
            ? rawFilename
            : '${isInline ? 'inline' : 'attachment'}-${attachments.length + 1}.$fallbackExt';

        attachments.add(
          EmailAttachment(
            filename: filename,
            mimeType: effectiveMime,
            size: part.body?.size ?? 0,
            attachmentId: attachmentId,
            contentId: contentId,
            isInline: isInline,
          ),
        );
      }

      final children = part.parts;
      if (children != null) {
        for (final child in children) {
          walk(child);
        }
      }
    }

    walk(root);
    return attachments;
  }

  Future<void> sendReply({
    required String to,
    required String subject,
    required String body,
    String? threadId,
  }) async {
    final safeTo = to.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    final safeSubject = subject.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    final replySubject = RegExp(r'^re:', caseSensitive: false).hasMatch(safeSubject)
        ? safeSubject
        : 'Re: $safeSubject';

    final rawMime = [
      'To: $safeTo',
      'Subject: $replySubject',
      'Content-Type: text/plain; charset="UTF-8"',
      'MIME-Version: 1.0',
      '',
      body,
    ].join('\r\n');

    final encoded = base64Url.encode(utf8.encode(rawMime)).replaceAll('=', '');

    await _withApi((api) async {
      await api.users.messages.send(
        gmail.Message(
          raw: encoded,
          threadId: threadId,
        ),
        'me',
      );
    });
  }

  static String _header(List<gmail.MessagePartHeader>? headers, String name) {
    if (headers == null) return '';
    final target = name.toLowerCase();
    for (final h in headers) {
      if ((h.name ?? '').toLowerCase() == target) {
        return (h.value ?? '').trim();
      }
    }
    return '';
  }

  static ({String name, String email}) _parseSender(String rawFrom) {
    final cleaned = rawFrom.trim();
    final angleMatch = RegExp(r'^(.*?)<([^>]+)>$').firstMatch(cleaned);
    if (angleMatch != null) {
      final email = angleMatch.group(2)!.trim();
      final rawName = angleMatch
          .group(1)!
          .trim()
          .replaceAll(RegExp(r'^["\x27]|["\x27]$'), '');
      return (
        name: rawName.isNotEmpty ? rawName : email.split('@').first,
        email: email,
      );
    }
    if (cleaned.contains('@')) {
      return (name: cleaned.split('@').first, email: cleaned);
    }
    return (
      name: cleaned.isNotEmpty ? cleaned : 'Unknown Sender',
      email: cleaned.isNotEmpty ? cleaned : 'unknown@sender',
    );
  }

  static String _buildInitials(String name) {
    final parts = name
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '??';
    if (parts.length == 1) {
      final p = parts.first;
      return p.substring(0, p.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static Color _pickAvatarColor(String seed) {
    var hash = 0;
    for (var i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return _kAvatarPalette[hash % _kAvatarPalette.length];
  }

  static String _formatTimestamp(int epochMs) {
    if (epochMs <= 0) return 'Recent';
    final date = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final now = DateTime.now();
    final sameDay = date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
    if (sameDay) {
      final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return '$hour12:$minute $period';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (date.year == yesterday.year &&
        date.month == yesterday.month &&
        date.day == yesterday.day) {
      return 'Yesterday';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }

  static String _decodeBase64Url(String encoded) {
    try {
      final normalized = encoded.replaceAll('-', '+').replaceAll('_', '/');
      final padLen = (4 - (normalized.length % 4)) % 4;
      final padded = normalized + ('=' * padLen);
      return utf8.decode(base64.decode(padded), allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  static String? _findPartBody(gmail.MessagePart? part, String mimeType) {
    if (part == null) return null;
    final partMime = (part.mimeType ?? '').toLowerCase();
    final data = part.body?.data;
    if (partMime == mimeType.toLowerCase() && data != null && data.isNotEmpty) {
      final decoded = _decodeBase64Url(data);
      if (decoded.trim().isNotEmpty) return decoded;
    }
    final children = part.parts;
    if (children != null) {
      for (final child in children) {
        final found = _findPartBody(child, mimeType);
        if (found != null) return found;
      }
    }
    return null;
  }

  static String? _extractUnsubscribeUrl(String headerValue) {
    if (headerValue.isEmpty) return null;
    final matches = RegExp(r'<([^>]+)>').allMatches(headerValue);
    final candidates = matches.isNotEmpty
        ? matches.map((m) => m.group(1)!.trim()).toList()
        : [headerValue.trim()];
    for (final c in candidates) {
      if (RegExp(r'^https://', caseSensitive: false).hasMatch(c)) return c;
    }
    for (final c in candidates) {
      if (RegExp(r'^mailto:', caseSensitive: false).hasMatch(c)) return c;
    }
    return null;
  }

  @visibleForTesting
  static EmailItem mapMessageToEmailItem(
    gmail.Message msg, {
    bool hasRepliedBefore = false,
  }) {
    final headers = msg.payload?.headers;
    final fromHeader = _header(headers, 'From');
    final subjectHeader = _header(headers, 'Subject');
    final subject = subjectHeader.isNotEmpty ? subjectHeader : '(No subject)';
    final unsubHeader = _header(headers, 'List-Unsubscribe');
    final listIdHeader = _header(headers, 'List-Id');
    final precedenceHeader = _header(headers, 'Precedence').toLowerCase();

    final sender = _parseSender(fromHeader);
    final internalMs = int.tryParse(msg.internalDate ?? '');
    final receivedAt = (internalMs != null && internalMs > 0)
        ? internalMs
        : DateTime.now().millisecondsSinceEpoch;

    final hasUnsubHeader = unsubHeader.isNotEmpty;
    final hasBulkHeader = listIdHeader.isNotEmpty ||
        precedenceHeader == 'bulk' ||
        precedenceHeader == 'list';

    final plain = _findPartBody(msg.payload, 'text/plain');
    final rawHtml = _findPartBody(msg.payload, 'text/html');
    String body;
    String? bodyHtml;
    List<EmailBodyLink> bodyLinks = const [];

    if (rawHtml != null && rawHtml.trim().isNotEmpty) {
      final sanitized = sanitizeEmailHtml(rawHtml);
      if (sanitized.isNotEmpty) {
        bodyHtml = sanitized;
      }
    }

    if (plain != null && plain.trim().isNotEmpty) {
      body = plain
          .replaceAll('\r\n', '\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
      if (body.length > 3500) {
        body = body.substring(0, 3500);
      }
    } else if (rawHtml != null && rawHtml.trim().isNotEmpty) {
      final extracted = extractHtmlTextAndLinks(rawHtml, maxLength: 3500);
      body = extracted.text;
      bodyLinks = extracted.links;
    } else if ((msg.snippet ?? '').trim().isNotEmpty) {
      final extracted = extractHtmlTextAndLinks(msg.snippet!, maxLength: 3500);
      body = extracted.text;
      bodyLinks = extracted.links;
    } else {
      body = '(No preview available)';
    }

    final labelIds = msg.labelIds ?? const <String>[];
    final isPromoOrSocial = labelIds.contains('CATEGORY_PROMOTIONS') ||
        labelIds.contains('CATEGORY_SOCIAL');

    return EmailItem(
      id: 'gmail-${msg.id ?? receivedAt}',
      gmailId: msg.id,
      threadId: msg.threadId,
      source: DataSourceMode.gmail,
      senderName: sender.name,
      senderEmail: sender.email,
      avatarInitials: _buildInitials(sender.name),
      avatarColor: _pickAvatarColor(sender.email),
      timestamp: _formatTimestamp(receivedAt),
      receivedAt: receivedAt,
      subject: subject,
      body: body,
      bodyHtml: bodyHtml,
      bodyLinks: bodyLinks,
      attachments: extractAttachments(msg.payload),
      isKnownContact: false,
      hasRepliedBefore: hasRepliedBefore,
      isSenderAuthenticated: isSenderAuthenticated(headers, sender.email),
      isStarred: labelIds.contains('STARRED'),
      hasUnsubscribeHeader: hasUnsubHeader,
      hasBulkHeader: hasBulkHeader || isPromoOrSocial,
      unsubscribeUrl: _extractUnsubscribeUrl(unsubHeader),
      suggestedVoiceNote: '',
    );
  }
}
