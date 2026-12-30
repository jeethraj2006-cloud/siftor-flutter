import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

/// Done marks an email as read. Siftor loads only unread mail, so a finished
/// email does not return after a restart.
const String kInboxQuery = 'in:inbox is:unread';

const String kGmailModifyScope = 'https://www.googleapis.com/auth/gmail.modify';

/// Non-secret preference key storing only the last connected account email so
/// Siftor can cleanly restore the session silently on startup (no raw tokens
/// are ever persisted to disk).
const String kConnectedEmailPrefKey = 'siftor_connected_email_v1';

/// Headers required for on-device Human-First sorting, DMARC checks,
/// Reply-To resolution, threading, and unsubscribe links during metadata-first
/// inbox syncs.
const List<String> _kMetadataHeaders = [
  'From',
  'Subject',
  'Date',
  'List-Unsubscribe',
  'List-Id',
  'Precedence',
  'Auto-Submitted',
  'Authentication-Results',
  'Reply-To',
  'Message-ID',
  'References',
];

const List<Duration> _kRateLimitBackoff = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

const String _rateLimitedMessage =
    'Gmail is briefly busy — please try again in a moment.';

typedef ParsedMessageDetail = ({
  String body,
  String? bodyHtml,
  List<EmailBodyLink> bodyLinks,
  List<EmailAttachment> attachments,
});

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

const _sessionExpired = GmailAuthException(
  'Your Gmail session expired. Open Settings and refresh to reconnect.',
  statusCode: 401,
);

/// Runs [task] for each item, a few at a time, to stay below the Gmail rate
/// limit. The results have the same order as [items].
Future<List<R>> runInSmallBatches<T, R>(
  List<T> items,
  Future<R> Function(T item) task,
) async {
  const batchSize = 6;
  final results = <R>[];
  for (var i = 0; i < items.length; i += batchSize) {
    if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 50));
    results.addAll(await Future.wait(items.skip(i).take(batchSize).map(task)));
  }
  return results;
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
  GmailService({
    @visibleForTesting Future<void> Function(Duration)? retryDelay,
  }) : _retryDelay = retryDelay ?? Future<void>.delayed;

  final Future<void> Function(Duration) _retryDelay;

  // Lazily initialized so Web Demo Mode never crashes on missing Web Client ID
  GoogleSignIn? _googleSignIn;

  // Strict in-memory session caches (never written to SharedPreferences or disk)
  GoogleSignInAccount? _account;
  String? _cachedAccountEmail;
  final Map<String, bool> _knownContactCache = <String, bool>{};
  final Map<String, ParsedMessageDetail> _fullBodyCache =
      <String, ParsedMessageDetail>{};

  void _clearSessionCaches() {
    _cachedAccountEmail = null;
    _knownContactCache.clear();
    _fullBodyCache.clear();
  }

  Future<void> _persistConnectedEmail(String? email) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (email == null || email.trim().isEmpty) {
        await prefs.remove(kConnectedEmailPrefKey);
      } else {
        await prefs.setString(kConnectedEmailPrefKey, email.trim().toLowerCase());
      }
    } catch (_) {
      // Ignore storage errors (e.g., unmocked prefs in pure unit tests).
    }
  }

  void _ensureAccountCaches(String email) {
    final normalized = email.toLowerCase();
    if (_cachedAccountEmail != null && _cachedAccountEmail != normalized) {
      _knownContactCache.clear();
      _fullBodyCache.clear();
    }
    _cachedAccountEmail = normalized;
  }

  /// Returns true when Gmail rejected a request due to per-user or project
  /// rate/quota limits (HTTP 429 or 403 rateLimitExceeded / userRateLimitExceeded
  /// / "Quota exceeded").
  @visibleForTesting
  static bool isRateLimitError(gmail.DetailedApiRequestError err) {
    if (err.status == 429) return true;
    if (err.status != 403) return false;
    final message = (err.message ?? '').toLowerCase();
    if (message.contains('ratelimitexceeded') ||
        message.contains('userratelimitexceeded') ||
        message.contains('quota exceeded')) {
      return true;
    }
    for (final detail in err.errors) {
      final reason = (detail.reason ?? '').toLowerCase();
      final detailMsg = (detail.message ?? '').toLowerCase();
      if (reason == 'ratelimitexceeded' ||
          reason == 'userratelimitexceeded' ||
          detailMsg.contains('quota exceeded')) {
        return true;
      }
    }
    return false;
  }

  Future<T> _retryRateLimit<T>(Future<T> Function() run) async {
    var attempt = 0;
    while (true) {
      try {
        return await run();
      } on gmail.DetailedApiRequestError catch (err) {
        if (!isRateLimitError(err)) rethrow;
        if (attempt >= _kRateLimitBackoff.length) {
          throw GmailAuthException(
            _rateLimitedMessage,
            statusCode: err.status,
          );
        }
        await _retryDelay(_kRateLimitBackoff[attempt]);
        attempt++;
      }
    }
  }

  bool get isConnected => _account != null;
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
      final account = await signInClient
          .signInSilently(suppressErrors: true)
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (account == null) return null;
      await account.authHeaders;
      _account = account;
      _ensureAccountCaches(account.email);
      await _persistConnectedEmail(account.email);
      return account.email;
    } catch (_) {
      _account = null;
      return null;
    }
  }

  Future<String> signIn() async {
    if (kIsWeb) {
      throw const GmailAuthException(
        'Live Gmail sign-in in Web preview requires a Web OAuth Client ID. Test live Gmail on the Android APK.',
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
      await account.authHeaders;
      _account = account;
      _ensureAccountCaches(account.email);
      await _persistConnectedEmail(account.email);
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
    _account = null;
    _clearSessionCaches();
    await _persistConnectedEmail(null);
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
    final initialAccount = _account;
    if (initialAccount == null) throw _sessionExpired;
    var account = initialAccount;
    var authRetried = false;
    var silentRefreshed = false;
    var rateLimitAttempt = 0;
    while (true) {
      try {
        return await _runWithToken(account, run);
      } on gmail.DetailedApiRequestError catch (err) {
        if (err.status == 401 && !authRetried) {
          authRetried = true;
          // Android can return an expired token from its cache. Clear the cache
          // and try one more time. Gmail did not run the rejected request, so
          // this cannot send a reply twice.
          try {
            await account.clearAuthCache();
            continue;
          } catch (_) {
            // Fall through to silent sign-in recovery before giving up.
          }
        }
        if (err.status == 401 && !silentRefreshed) {
          silentRefreshed = true;
          final signInClient = _googleSignIn;
          if (signInClient != null) {
            try {
              final refreshed =
                  await signInClient.signInSilently(suppressErrors: true);
              if (refreshed != null) {
                await refreshed.authHeaders;
                if (identical(_account, account)) {
                  _account = refreshed;
                  _ensureAccountCaches(refreshed.email);
                  await _persistConnectedEmail(refreshed.email);
                  account = refreshed;
                  continue;
                }
              }
            } catch (_) {
              // Fall through to session expiration below.
            }
          }
        }
        if (isRateLimitError(err)) {
          if (rateLimitAttempt < _kRateLimitBackoff.length) {
            await _retryDelay(_kRateLimitBackoff[rateLimitAttempt]);
            rateLimitAttempt++;
            continue;
          }
          throw GmailAuthException(
            _rateLimitedMessage,
            statusCode: err.status,
          );
        }
        if (err.status == 401) {
          // Do not sign out an account that the user connected in the meantime.
          if (identical(_account, account)) {
            _account = null;
            _clearSessionCaches();
            await _persistConnectedEmail(null);
          }
          throw _sessionExpired;
        }
        throw GmailAuthException(
          err.message ?? 'Gmail API error (${err.status}).',
          statusCode: err.status,
        );
      } on http.ClientException {
        throw const GmailAuthException(
          'Siftor cannot reach Gmail. Check your internet connection.',
        );
      }
    }
  }

  Future<T> _runWithToken<T>(
    GoogleSignInAccount account,
    Future<T> Function(gmail.GmailApi api) run,
  ) async {
    final client = _GoogleAuthHttpClient(await account.authHeaders);
    try {
      return await run(gmail.GmailApi(client));
    } finally {
      client.close();
    }
  }

  Future<({String email, List<EmailItem> messages, String? nextPageToken})>
      fetchInbox({
    int maxResults = 50,
    String? pageToken,
  }) async {
    return _withApi((api) async {
      String profileEmail;
      gmail.ListMessagesResponse listResp;
      if (pageToken != null && connectedEmail != null) {
        profileEmail = connectedEmail!;
        listResp = await _retryRateLimit(
          () => api.users.messages.list(
            'me',
            q: kInboxQuery,
            maxResults: maxResults,
            pageToken: pageToken,
          ),
        );
      } else {
        // Fetch profile and message list concurrently to cut a full round-trip.
        final results = await Future.wait<Object>([
          _retryRateLimit(() => api.users.getProfile('me')),
          _retryRateLimit(
            () => api.users.messages.list(
              'me',
              q: kInboxQuery,
              maxResults: maxResults,
              pageToken: pageToken,
            ),
          ),
        ]);
        final profile = results[0] as gmail.Profile;
        profileEmail = profile.emailAddress ?? connectedEmail ?? 'Gmail';
        listResp = results[1] as gmail.ListMessagesResponse;
      }
      _ensureAccountCaches(profileEmail);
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

      // Metadata-first: fetch only sorting/header fields for the whole batch.
      // Full HTML bodies and attachments load lazily for visible top cards.
      final fetchedMessages =
          await runInSmallBatches(ids, (id) => _getMessageMetadata(api, id));
      final rawMessages = fetchedMessages.whereType<gmail.Message>().toList();
      final items = <EmailItem>[];
      // Parse metadata in small slices so large batches never drop frames
      // while the user is actively swiping.
      for (var i = 0; i < rawMessages.length; i += 6) {
        if (i > 0) await Future<void>.delayed(Duration.zero);
        final end =
            (i + 6 < rawMessages.length) ? i + 6 : rawMessages.length;
        for (var j = i; j < end; j++) {
          var mapped = mapMessageToEmailItem(
            rawMessages[j],
            isFullBody: false,
          );
          final cachedDetail =
              mapped.gmailId != null ? _fullBodyCache[mapped.gmailId!] : null;
          if (cachedDetail != null) {
            mapped = mapped.copyWith(
              body: cachedDetail.body,
              bodyHtml: cachedDetail.bodyHtml,
              bodyLinks: cachedDetail.bodyLinks,
              attachments: cachedDetail.attachments,
              isFullBodyLoaded: true,
            );
          }
          // The Gmail search index can be some seconds behind the labels.
          if (mapped.isUnread) items.add(mapped);
        }
      }
      final uncachedCandidates = items
          .where(_canBeKnownContact)
          .map((e) => e.senderEmail.toLowerCase())
          .toSet()
          .where((addr) => !_knownContactCache.containsKey(addr))
          .toList();
      await runInSmallBatches(uncachedCandidates, (address) async {
        final known = await _hasWrittenTo(api, address);
        // Do not remember a failed lookup. The next page tries again.
        if (known != null) _knownContactCache[address] = known;
      });

      final results = [
        for (final item in items)
          (_knownContactCache[item.senderEmail.toLowerCase()] ?? false) &&
                  _canBeKnownContact(item)
              ? item.copyWith(hasRepliedBefore: true)
              : item,
      ];
      return (
        email: profileEmail,
        messages: results,
        nextPageToken: nextToken,
      );
    });
  }

  /// Lazily fetches and caches the full MIME body/HTML/attachments for a single
  /// message (`format: 'full'`). Returns cached data immediately on repeat calls,
  /// or null if the message was deleted (404).
  Future<ParsedMessageDetail?> fetchMessageDetail(String gmailId) async {
    final cached = _fullBodyCache[gmailId];
    if (cached != null) return cached;
    final account = _account;
    final detail = await _withApi((api) async {
      try {
        final msg = await api.users.messages.get('me', gmailId, format: 'full');
        return _extractBodyContent(msg);
      } on gmail.DetailedApiRequestError catch (err) {
        if (err.status == 404) return null;
        rethrow;
      }
    });
    if (detail != null && identical(_account, account)) {
      _fullBodyCache[gmailId] = detail;
    }
    return detail;
  }

  /// Returns null if the message no longer exists. Another mail app can delete
  /// it after Gmail returns the list.
  Future<gmail.Message?> _getMessageMetadata(
    gmail.GmailApi api,
    String id,
  ) async {
    try {
      return await _retryRateLimit(
        () => api.users.messages.get(
          'me',
          id,
          format: 'metadata',
          metadataHeaders: _kMetadataHeaders,
        ),
      );
    } on gmail.DetailedApiRequestError catch (err) {
      if (err.status == 404) return null;
      rethrow;
    }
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

  /// Looks in the Sent folder for an email to [address]. Returns null if the
  /// lookup failed.
  Future<bool?> _hasWrittenTo(gmail.GmailApi api, String address) async {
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
      return null;
    } catch (_) {
      return null;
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
    final results = _withoutQuotesAndComments(
      _header(headers, 'Authentication-Results').toLowerCase(),
    )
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

  /// Removes quoted strings and comments from a header value. Comments can
  /// contain other comments, and a backslash escapes the next character. If a
  /// quote or a comment does not end, this removes the rest of the value.
  static String _withoutQuotesAndComments(String value) {
    final result = StringBuffer();
    var inQuotes = false;
    var commentDepth = 0;
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      final isOutside = !inQuotes && commentDepth == 0;
      if (char == r'\') {
        i++;
      } else if (char == '"' && commentDepth == 0) {
        inQuotes = !inQuotes;
      } else if (char == '(' && !inQuotes) {
        commentDepth++;
      } else if (char == ')' && commentDepth > 0) {
        commentDepth--;
      } else if (isOutside) {
        result.write(char);
      }
    }
    return result.toString();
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

  /// Stars the message and marks it as read in a single Gmail API call,
  /// keeping the INBOX label intact.
  Future<void> starAndMarkAsRead(String gmailId) async {
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(
          addLabelIds: const ['STARRED'],
          removeLabelIds: const ['UNREAD'],
        ),
        'me',
        gmailId,
      );
    });
  }

  /// Restores a message's pre-swipe STARRED and UNREAD labels in a single
  /// Gmail API call. No-ops when the message was already starred and read.
  Future<void> restoreStarAndReadState(
    String gmailId, {
    required bool wasStarred,
    required bool wasUnread,
  }) async {
    if (wasStarred && !wasUnread) return;
    await _withApi((api) async {
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(
          addLabelIds: wasUnread ? const ['UNREAD'] : null,
          removeLabelIds: wasStarred ? null : const ['STARRED'],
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
      // Gmail removes the INBOX label when it moves a message to Trash.
      await api.users.messages.modify(
        gmail.ModifyMessageRequest(addLabelIds: ['INBOX']),
        'me',
        gmailId,
      );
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
      return base64Url.decode(base64Url.normalize(data));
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
    String? messageIdHeader,
    String? referencesHeader,
  }) async {
    final rawMime = buildReplyMime(
      to: to,
      subject: subject,
      body: body,
      messageIdHeader: messageIdHeader,
      referencesHeader: referencesHeader,
    );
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

  /// Builds the RFC 5322 text of a reply.
  @visibleForTesting
  static String buildReplyMime({
    required String to,
    required String subject,
    required String body,
    String? messageIdHeader,
    String? referencesHeader,
  }) {
    String oneLine(String? value) =>
        (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

    final safeSubject = oneLine(subject);
    final replySubject =
        RegExp(r'^re:', caseSensitive: false).hasMatch(safeSubject)
            ? safeSubject
            : 'Re: $safeSubject';
    final messageId = oneLine(messageIdHeader);
    final references = oneLine('${referencesHeader ?? ''} $messageId');
    final encodedBody = base64
        .encode(utf8.encode(body.replaceAll(RegExp(r'\r\n?|\n'), '\r\n')))
        .replaceAllMapped(RegExp('.{76}'), (m) => '${m[0]}\r\n');

    return [
      'To: ${oneLine(to)}',
      'Subject: ${_encodeHeaderText(replySubject)}',
      if (messageId.isNotEmpty) ...[
        'In-Reply-To: $messageId',
        // One reference on each line, because a header line has a length limit.
        'References: ${references.replaceAll(' ', '\r\n ')}',
      ],
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset="UTF-8"',
      'Content-Transfer-Encoding: base64',
      '',
      encodedBody,
    ].join('\r\n');
  }

  /// Encodes header text that is not ASCII, as RFC 2047 requires. Each encoded
  /// word has a limit of 75 characters and must contain complete characters.
  static String _encodeHeaderText(String text) {
    if (RegExp(r'^[\x20-\x7E]*$').hasMatch(text)) return text;
    const maxBytes = 45;
    final words = <String>[];
    var bytes = <int>[];
    void flush() {
      words.add('=?UTF-8?B?${base64.encode(bytes)}?=');
      bytes = <int>[];
    }

    for (final rune in text.runes) {
      final encoded = utf8.encode(String.fromCharCode(rune));
      if (bytes.length + encoded.length > maxBytes) flush();
      bytes.addAll(encoded);
    }
    flush();
    return words.join('\r\n ');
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

  /// Returns the addresses in a Reply-To header, or null if the header has none
  /// or gives only [senderEmail].
  static String? _parseReplyTo(String header, String senderEmail) {
    if (header.isEmpty || header.length > 2000) return null;
    // Split at commas that are not inside a quoted name.
    final addresses = header
        .split(RegExp(r',(?=(?:[^"]*"[^"]*")*[^"]*$)'))
        .map((part) => _parseSender(part).email)
        .where(_plainAddress.hasMatch)
        .toSet();
    final isSender = addresses.length == 1 &&
        addresses.single.toLowerCase() == senderEmail.toLowerCase();
    return addresses.isEmpty || isSender ? null : addresses.join(', ');
  }

  static String _buildInitials(String name) {
    final parts = name
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '??';
    final initials = parts.length == 1
        ? parts.first.runes.take(2)
        : [parts.first.runes.first, parts.last.runes.first];
    return String.fromCharCodes(initials).toUpperCase();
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
    final yesterday = DateTime(now.year, now.month, now.day - 1);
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
    final monthAndDay = '${months[date.month - 1]} ${date.day}';
    return date.year == now.year ? monthAndDay : '$monthAndDay, ${date.year}';
  }

  static String _decodeBase64Url(String encoded) {
    try {
      return utf8.decode(
        base64Url.decode(base64Url.normalize(encoded)),
        allowMalformed: true,
      );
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

  static const int _maxBodyLength = 3500;

  static ParsedMessageDetail _extractBodyContent(gmail.Message msg) {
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
      final text = plain
          .replaceAll('\r\n', '\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
      body = truncateText(text, _maxBodyLength);
      // The card shows the full HTML body if there is one.
      if (body.length < text.length && bodyHtml == null) {
        body = '$body\n\n[Message shortened. Open Gmail to read the rest.]';
      }
    } else if (rawHtml != null && rawHtml.trim().isNotEmpty) {
      final extracted =
          extractHtmlTextAndLinks(rawHtml, maxLength: _maxBodyLength);
      body = extracted.text;
      bodyLinks = extracted.links;
    } else if ((msg.snippet ?? '').trim().isNotEmpty) {
      final extracted =
          extractHtmlTextAndLinks(msg.snippet!, maxLength: _maxBodyLength);
      body = extracted.text;
      bodyLinks = extracted.links;
    } else {
      body = '(No preview available)';
    }

    return (
      body: body,
      bodyHtml: bodyHtml,
      bodyLinks: bodyLinks,
      attachments: extractAttachments(msg.payload),
    );
  }

  @visibleForTesting
  static EmailItem mapMessageToEmailItem(
    gmail.Message msg, {
    bool hasRepliedBefore = false,
    bool isFullBody = true,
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

    final detail = _extractBodyContent(msg);

    final messageIdHeader = _header(headers, 'Message-ID');
    final referencesHeader = _header(headers, 'References');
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
      body: detail.body,
      bodyHtml: detail.bodyHtml,
      bodyLinks: detail.bodyLinks,
      attachments: detail.attachments,
      isFullBodyLoaded: isFullBody,
      isKnownContact: false,
      hasRepliedBefore: hasRepliedBefore,
      isSenderAuthenticated: isSenderAuthenticated(headers, sender.email),
      isStarred: labelIds.contains('STARRED'),
      isUnread: labelIds.contains('UNREAD'),
      replyTo: _parseReplyTo(_header(headers, 'Reply-To'), sender.email),
      messageIdHeader: messageIdHeader.isEmpty ? null : messageIdHeader,
      referencesHeader: referencesHeader.isEmpty ? null : referencesHeader,
      hasUnsubscribeHeader: hasUnsubHeader,
      hasBulkHeader: hasBulkHeader || isPromoOrSocial,
      unsubscribeUrl: _extractUnsubscribeUrl(unsubHeader),
      suggestedVoiceNote: '',
    );
  }
}
