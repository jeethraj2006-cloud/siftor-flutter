import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/attachment_opener.dart';
import '../logic/email_priority_scorer.dart';
import '../logic/gmail_service.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import '../widgets/bottom_action_bar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/connect_gmail_view.dart';
import '../widgets/gesture_guide_overlay.dart';
import '../widgets/inbox_zero_view.dart';
import '../widgets/list_view_panel.dart';
import '../widgets/privacy_trust_card.dart';
import '../widgets/saved_later_view.dart';
import '../widgets/siftor_loading_view.dart';
import '../widgets/swipe_card_deck.dart';
import '../widgets/toast_banner.dart';
import '../widgets/touch_target.dart';
import '../widgets/voice_reply_sheet.dart';

class SiftorHomeScreen extends StatefulWidget {
  const SiftorHomeScreen({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
    this.gmailService,
  });

  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  /// Tests use this parameter to supply a fake Gmail service.
  final GmailService? gmailService;

  @override
  State<SiftorHomeScreen> createState() => _SiftorHomeScreenState();
}

class _SiftorHomeScreenState extends State<SiftorHomeScreen> {
  static const String _keyPrivacySeen = 'siftor_privacy_seen_v1';
  static const String _keySyncPref = 'siftor_sync_gmail_v1';
  static const String _keyMuted = 'siftor_muted_senders_v1';
  static const String _keyProgressDate = 'siftor_progress_date_v1';
  static const String _keyProgressToday = 'siftor_progress_today_v1';
  static const String _keyProgressTotal = 'siftor_progress_total_v1';

  static String _todayString() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  static String _gestureGuideKey(String email) =>
      'hasSeenGestureGuide_${email.trim().toLowerCase()}';

  static const String _syncOffMessage =
      'Not sent · Turn on Sync actions to Gmail to reply';

  late final GmailService _gmailService =
      widget.gmailService ?? GmailService();
  final Set<String> _sendingReplyIds = <String>{};
  final Set<String> _loadingAttachmentIds = <String>{};
  final Set<String> _loadingBodyIds = <String>{};

  /// Replies that Siftor did not send. They stay in memory only.
  final Map<String, ReplyDraft> _replyDrafts = <String, ReplyDraft>{};

  SharedPreferences? _prefs;
  bool _hasSeenPrivacy = true; // Avoid flash before prefs load
  bool _privacyDialogOpen = false;
  bool _showGestureGuide = false;

  ViewMode _viewMode = ViewMode.stack;
  String? _focusedEmailId;
  Set<String> _selectedIds = <String>{};
  String _listSearchQuery = '';

  static const int _initialPageSize = 18;
  static const int _gmailPageSize = 50;
  static const int _prefetchThreshold = 20;
  static const int _fullBodyPrefetchCount = 5;

  final DataSourceMode _sourceMode = DataSourceMode.gmail;
  String? _gmailEmail;
  String? _gmailError;
  bool _isRestoringSession = true;
  bool _isConnectingGmail = false;
  bool _isLoadingGmail = false;
  bool _isLoadingMore = false;
  String? _nextPageToken;
  bool _syncGmailActions = true;
  List<String> _mutedSenders = [];
  String _progressDate = '';
  int _clearedToday = 0;
  int _clearedTotal = 0;
  int _sessionCleared = 0;
  bool _milestone10Shown = false;
  int _gmailFetchGen = 0;

  bool get _isSignedIn => _gmailEmail != null;

  /// Changes when the inbox belongs to a different account or mode. A Gmail
  /// request that ends in a later session must not change the lists.
  int _session = 0;
  bool _isUndoing = false;

  /// True after Siftor loads a second page. Each finished email leaves the
  /// unread search, so the next page can start too far down the list. Siftor
  /// loads the first page again before it shows Inbox Zero.
  bool _recheckFirstPage = false;

  bool get _hasMoreGmail => _nextPageToken != null || _recheckFirstPage;

  List<ScoredEmail> _activeEmails = [];
  List<ScoredEmail> _savedForLater = [];
  List<ScoredEmail> _archivedEmails = [];
  List<ScoredEmail> _unsubEmails = [];
  List<ScoredEmail> _trashedEmails = [];
  List<HistoryBatch> _history = [];

  PendingCardExit? _pendingExit;

  /// The exit that the next frame reverses. See [_slideBack].
  PendingCardExit? _undoneExit;
  ToastMessage? _toast;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    unawaited(clearAttachmentCache());
    _loadPrefs();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final seen = prefs.getBool(_keyPrivacySeen) ?? false;
    final sync = prefs.getBool(_keySyncPref) ?? true;
    final muted = prefs.getStringList(_keyMuted) ?? const <String>[];
    final today = _todayString();
    final savedDate = prefs.getString(_keyProgressDate) ?? '';
    final clearedToday =
        savedDate == today ? (prefs.getInt(_keyProgressToday) ?? 0) : 0;
    final clearedTotal = prefs.getInt(_keyProgressTotal) ?? 0;

    setState(() {
      _prefs = prefs;
      _hasSeenPrivacy = seen;
      _syncGmailActions = sync;
      _mutedSenders = List<String>.from(muted);
      _progressDate = today;
      _clearedToday = clearedToday;
      _clearedTotal = clearedTotal;
    });

    await _restoreGmailSession();
  }

  /// Records a delta in cleared emails for local session progress.
  /// Returns true on the single action that crosses 10 cleared this session.
  bool _recordCleared(int delta) {
    final today = _todayString();
    if (_progressDate != today) {
      _progressDate = today;
      _clearedToday = 0;
    }
    _clearedToday = math.max(0, _clearedToday + delta);
    _clearedTotal = math.max(0, _clearedTotal + delta);
    _sessionCleared = math.max(0, _sessionCleared + delta);
    _prefs?.setString(_keyProgressDate, _progressDate);
    _prefs?.setInt(_keyProgressToday, _clearedToday);
    _prefs?.setInt(_keyProgressTotal, _clearedTotal);
    if (delta > 0 && !_milestone10Shown && _sessionCleared >= 10) {
      _milestone10Shown = true;
      return true;
    }
    return false;
  }

  Future<void> _restoreGmailSession() async {
    final gen = _gmailFetchGen;
    final restoredEmail = await _gmailService.trySilentSignIn();
    if (!mounted || gen != _gmailFetchGen) return;
    if (restoredEmail == null || _isConnectingGmail || _isSignedIn) {
      setState(() => _isRestoringSession = false);
      return;
    }
    await _loadGmailInbox(
      isNewInteractiveConnect: false,
      onSuccessClose: () {
        if (_privacyDialogOpen && mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    );
    if (mounted && gen == _gmailFetchGen) {
      setState(() => _isRestoringSession = false);
    }
  }

  Future<void> _maybeShowGestureGuide(String email) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    if (!mounted) return;
    final key = _gestureGuideKey(email);
    if (prefs.getBool(key) == true) return;
    await prefs.setBool(key, true);
    if (!mounted) return;
    setState(() => _showGestureGuide = true);
  }

  Future<void> _connectGmailInteractive({
    VoidCallback? onSuccessClose,
    VoidCallback? onModalUpdate,
  }) async {
    if (_isConnectingGmail || _isLoadingGmail) return;
    setState(() {
      _isConnectingGmail = true;
      _gmailError = null;
    });
    onModalUpdate?.call();
    try {
      await _gmailService.signIn();
      if (!mounted) return;
      await _loadGmailInbox(
        isNewInteractiveConnect: true,
        onSuccessClose: onSuccessClose ?? () {},
      );
    } on GmailAuthException catch (err) {
      if (!mounted) return;
      setState(() => _gmailError = err.message);
    } catch (err) {
      if (!mounted) return;
      setState(() => _gmailError = 'Google sign-in failed: $err');
    } finally {
      if (mounted) {
        setState(() {
          _isConnectingGmail = false;
          _isRestoringSession = false;
        });
        onModalUpdate?.call();
      }
    }
  }

  void _showToast(
    String text,
    ToastTone tone, {
    bool canUndo = false,
    String? actionLabel,
    String? actionHref,
  }) {
    _toastTimer?.cancel();
    setState(() {
      _toast = ToastMessage(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        text: text,
        tone: tone,
        canUndo: canUndo,
        actionLabel: actionLabel,
        actionHref: actionHref,
      );
    });
    // An error or a button needs more time than a status message.
    final isLong =
        canUndo || actionHref != null || tone == ToastTone.unsub;
    final duration = Duration(milliseconds: isLong ? 5500 : 3200);
    _toastTimer = Timer(duration, () {
      if (mounted) {
        setState(() => _toast = null);
      }
    });
  }

  List<ScoredEmail> get _stackCards {
    if (_focusedEmailId == null) return _activeEmails;
    final idx = _activeEmails.indexWhere((e) => e.id == _focusedEmailId);
    if (idx <= 0) return _activeEmails;
    final target = _activeEmails[idx];
    return [target, ..._activeEmails.where((e) => e.id != _focusedEmailId)];
  }

  void _markPrivacySeen() {
    setState(() => _hasSeenPrivacy = true);
    _prefs?.setBool(_keyPrivacySeen, true);
  }

  void _startNewSession() {
    _session += 1;
    _recheckFirstPage = false;
    _replyDrafts.clear();
    _loadingBodyIds.clear();
    unawaited(clearAttachmentCache());
  }

  /// Lazily fetches full MIME bodies/HTML/attachments for only the top few
  /// cards in the active stack so we stay far below Gmail's per-minute quota.
  void _prefetchVisibleBodies() {
    if (_sourceMode != DataSourceMode.gmail || !_gmailService.isConnected) {
      return;
    }
    final candidates = _stackCards
        .take(_fullBodyPrefetchCount)
        .where(
          (e) =>
              e.source == DataSourceMode.gmail &&
              e.gmailId != null &&
              !e.isFullBodyLoaded &&
              !_loadingBodyIds.contains(e.gmailId),
        )
        .toList();
    if (candidates.isEmpty) return;

    final session = _session;
    for (final email in candidates) {
      final gmailId = email.gmailId!;
      _loadingBodyIds.add(gmailId);
      unawaited(_loadFullBodyFor(gmailId, session));
    }
  }

  Future<void> _loadFullBodyFor(String gmailId, int session) async {
    try {
      final detail = await _gmailService.fetchMessageDetail(gmailId);
      if (!mounted || session != _session || detail == null) return;

      bool needsUpdate(List<ScoredEmail> list) =>
          list.any((e) => e.gmailId == gmailId && !e.isFullBodyLoaded);
      if (!needsUpdate(_activeEmails) &&
          !needsUpdate(_savedForLater) &&
          !needsUpdate(_archivedEmails) &&
          !needsUpdate(_unsubEmails) &&
          !needsUpdate(_trashedEmails)) {
        return;
      }

      ScoredEmail merge(ScoredEmail e) {
        if (e.gmailId != gmailId || e.isFullBodyLoaded) return e;
        return e.copyWith(
          item: e.item.copyWith(
            body: detail.body,
            bodyHtml: detail.bodyHtml,
            bodyLinks: detail.bodyLinks,
            attachments: detail.attachments,
            isFullBodyLoaded: true,
          ),
        );
      }

      setState(() {
        _activeEmails = _activeEmails.map(merge).toList();
        _savedForLater = _savedForLater.map(merge).toList();
        _archivedEmails = _archivedEmails.map(merge).toList();
        _unsubEmails = _unsubEmails.map(merge).toList();
        _trashedEmails = _trashedEmails.map(merge).toList();
      });
    } catch (_) {
      // Keep showing the snippet and allow a retry if the card is revisited.
    } finally {
      if (session == _session) {
        _loadingBodyIds.remove(gmailId);
      }
    }
  }

  Future<void> _handleDisconnectGmail() async {
    _gmailFetchGen += 1;
    _startNewSession();
    await _gmailService.disconnect();
    if (!mounted) return;
    // The user can swipe Gmail cards while Google processes the request.
    _startNewSession();
    setState(() {
      _gmailEmail = null;
      _gmailError = null;
      _isRestoringSession = false;
      _isLoadingGmail = false;
      _isLoadingMore = false;
      _showGestureGuide = false;
      _nextPageToken = null;
      _pendingExit = null;
      _focusedEmailId = null;
      _selectedIds = <String>{};
      _listSearchQuery = '';
      _activeEmails = [];
      _savedForLater = [];
      _archivedEmails = [];
      _unsubEmails = [];
      _trashedEmails = [];
      _history = [];
      _viewMode = ViewMode.stack;
    });
    _showToast('Signed out of Gmail', ToastTone.neutral);
  }

  Future<void> _loadGmailInbox({
    required VoidCallback onSuccessClose,
    bool isNewInteractiveConnect = false,
  }) async {
    final gen = ++_gmailFetchGen;
    setState(() {
      _isLoadingGmail = true;
      _isLoadingMore = false;
      _nextPageToken = null;
      _recheckFirstPage = false;
      _gmailError = null;
    });
    try {
      // Stage 1: fetch the first small batch so the deck renders quickly,
      // then silently load the remaining 50-message batches in the background.
      final resp = await _gmailService.fetchInbox(maxResults: _initialPageSize);
      if (!mounted || gen != _gmailFetchGen) return;
      // A refresh of the same account keeps the work of the user. Emails that
      // the user already handled do not return to the stack.
      final isRefresh = _gmailEmail == resp.email;
      if (!isRefresh) _startNewSession();
      final seen = <String>{
        if (isRefresh) ..._triagedEmails.map((e) => e.id),
      };
      final uniqueMessages = <EmailItem>[];
      for (final msg in resp.messages) {
        if (seen.add(msg.id)) uniqueMessages.add(msg);
      }
      final sorted = defaultPriorityScorer.sortInbox(
        uniqueMessages,
        mutedSenders: _mutedSenders.toSet(),
      );
      setState(() {
        if (!isRefresh) {
          _savedForLater = [];
          _archivedEmails = [];
          _unsubEmails = [];
          _trashedEmails = [];
          _history = [];
        }
        _gmailEmail = resp.email;
        _nextPageToken = resp.nextPageToken;
        _activeEmails = sorted;
        _pendingExit = null;
        _focusedEmailId = null;
        _selectedIds = <String>{};
        _listSearchQuery = '';
        _viewMode = ViewMode.stack;
        _isLoadingGmail = false;
        _isRestoringSession = false;
      });
      _markPrivacySeen();
      onSuccessClose();
      if (isNewInteractiveConnect && !isRefresh) {
        await _maybeShowGestureGuide(resp.email);
      }
      if (!mounted || gen != _gmailFetchGen) return;
      _showToast(
        sorted.isEmpty
            ? isRefresh
                ? 'No new unread messages'
                : 'Connected — you have no unread Gmail messages'
            : 'Loaded ${sorted.length} Gmail ${sorted.length == 1 ? 'message' : 'messages'}',
        ToastTone.done,
      );
      final shouldFillInBackground =
          resp.messages.length >= _initialPageSize && resp.nextPageToken != null;
      _prefetchVisibleBodies();
      _maybeLoadMoreGmail(force: shouldFillInBackground);
    } on GmailAuthException catch (err) {
      if (!mounted || gen != _gmailFetchGen) return;
      setState(() {
        _gmailError = err.message;
        if (err.statusCode == 401) {
          _gmailEmail = null;
        }
      });
      _showToast(err.message, ToastTone.unsub);
    } catch (err) {
      if (!mounted || gen != _gmailFetchGen) return;
      final msg = 'Failed to load Gmail messages: $err';
      setState(() => _gmailError = msg);
      _showToast(msg, ToastTone.unsub);
    } finally {
      if (mounted && gen == _gmailFetchGen) {
        setState(() {
          _isLoadingGmail = false;
          _isRestoringSession = false;
        });
      }
    }
  }

  /// Loads the newest emails. If the session expired, this signs in first.
  Future<void> _refreshGmail() async {
    if (_isLoadingGmail || _isConnectingGmail) return;
    if (!_gmailService.isConnected) {
      setState(() {
        _isConnectingGmail = true;
        _gmailError = null;
      });
      try {
        await _gmailService.signIn();
      } catch (err) {
        if (!mounted) return;
        setState(() => _gmailError = '$err');
        _showToast('$err', ToastTone.unsub);
        return;
      } finally {
        if (mounted) setState(() => _isConnectingGmail = false);
      }
      if (!mounted) return;
    }
    await _loadGmailInbox(onSuccessClose: () {});
  }

  void _maybeLoadMoreGmail({bool force = false}) {
    if (_sourceMode != DataSourceMode.gmail ||
        _isLoadingGmail ||
        _isLoadingMore ||
        !_hasMoreGmail) {
      return;
    }
    if (!force && _activeEmails.length > _prefetchThreshold) return;
    unawaited(_loadMoreGmailInbox());
  }

  Future<void> _loadMoreGmailInbox() async {
    final token = _nextPageToken;
    if (!_hasMoreGmail || _isLoadingMore || _isLoadingGmail) return;
    final isRecheck = token == null;
    final gen = _gmailFetchGen;
    _isLoadingMore = true;
    // Only rebuild while the loading indicator is actually visible on screen,
    // so silent background prefetches never disturb an active swipe gesture.
    if (_viewMode == ViewMode.list || _activeEmails.isEmpty) {
      setState(() {});
    }

    var shouldChainNext = false;
    var hadTransientError = false;
    try {
      final resp = await _gmailService.fetchInbox(
        maxResults: _gmailPageSize,
        pageToken: token,
      );
      if (!mounted || gen != _gmailFetchGen) return;

      final existingIds = <String>{
        ..._activeEmails.map((e) => e.id),
        ..._triagedEmails.map((e) => e.id),
      };
      final fresh = <EmailItem>[];
      for (final msg in resp.messages) {
        if (existingIds.add(msg.id)) {
          fresh.add(msg);
        }
      }
      final sortedNew = defaultPriorityScorer.sortInbox(
        fresh,
        mutedSenders: _mutedSenders.toSet(),
      );
      // Guard against repeating the exact same token forever.
      final nextToken =
          resp.nextPageToken == token ? null : resp.nextPageToken;

      final prevHasMore = _hasMoreGmail;
      // A second look at the first page ends when it finds nothing new.
      _recheckFirstPage = !isRecheck || sortedNew.isNotEmpty;
      _nextPageToken = _recheckFirstPage ? nextToken : null;

      if (sortedNew.isNotEmpty ||
          _activeEmails.isEmpty ||
          prevHasMore != _hasMoreGmail ||
          _viewMode == ViewMode.list) {
        setState(() {
          if (sortedNew.isNotEmpty) {
            // Append sorted batch behind existing cards so the current card,
            // peek order, scroll position, and swipe state never reset.
            _activeEmails = [..._activeEmails, ...sortedNew];
          }
        });
        if (sortedNew.isNotEmpty) {
          _prefetchVisibleBodies();
        }
      }

      // Re-check immediately after append if more pages remain and the user
      // swiped rapidly while this batch was in flight. Save the final page-1
      // recheck (_nextPageToken == null) until the stack is actually empty.
      if ((_nextPageToken != null &&
              _activeEmails.length <= _prefetchThreshold) ||
          (sortedNew.isEmpty && _activeEmails.isEmpty && _hasMoreGmail)) {
        shouldChainNext = true;
      }
    } on GmailAuthException catch (err) {
      if (!mounted || gen != _gmailFetchGen) return;
      if (err.statusCode == 401) {
        setState(() {
          _gmailEmail = null;
          _gmailError = err.message;
          _nextPageToken = null;
          _recheckFirstPage = false;
        });
        _showToast(err.message, ToastTone.unsub);
      } else {
        hadTransientError = true;
        if (_activeEmails.isEmpty) {
          // The user waits for this batch. A background load fails silently.
          _showToast(err.message, ToastTone.unsub);
        }
      }
    } catch (_) {
      // Leave _nextPageToken intact so a subsequent swipe or scroll retries cleanly.
      hadTransientError = true;
    } finally {
      if (mounted && gen == _gmailFetchGen) {
        final shouldRebuild = _viewMode == ViewMode.list ||
            _activeEmails.isEmpty ||
            !_hasMoreGmail;
        _isLoadingMore = false;
        if (shouldRebuild) {
          setState(() {});
        }
      }
    }

    if (shouldChainNext &&
        !hadTransientError &&
        mounted &&
        gen == _gmailFetchGen) {
      _maybeLoadMoreGmail();
    }
  }

  void _openPrivacyModal() {
    if (_privacyDialogOpen) return;
    _privacyDialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return PrivacyTrustDialog(
              isFirstLaunch: !_hasSeenPrivacy,
              isConnected: _isSignedIn,
              gmailEmail: _gmailEmail,
              gmailError: _gmailError,
              isConnectingGmail: _isConnectingGmail,
              isLoadingGmail: _isLoadingGmail,
              syncGmailActions: _syncGmailActions,
              mutedSenders: _mutedSenders,
              clearedToday: _clearedToday,
              clearedTotal: _clearedTotal,
              onUnmuteSender: (sender) {
                _handleUnmute(sender);
                setModalState(() {});
              },
              onToggleSyncGmailActions: () {
                setState(() => _syncGmailActions = !_syncGmailActions);
                setModalState(() {});
                _prefs?.setBool(_keySyncPref, _syncGmailActions);
              },
              onConnectGmail: () => _connectGmailInteractive(
                onSuccessClose: () {
                  if (dialogCtx.mounted && Navigator.of(dialogCtx).canPop()) {
                    Navigator.of(dialogCtx).pop();
                  }
                },
                onModalUpdate: () {
                  if (ctx.mounted) setModalState(() {});
                },
              ),
              onDisconnectGmail: () async {
                await _handleDisconnectGmail();
                if (ctx.mounted) setModalState(() {});
              },
              onRefreshGmail: () async {
                final refresh = _refreshGmail();
                setModalState(() {});
                await refresh;
                if (ctx.mounted) setModalState(() {});
              },
              onDismiss: () {
                _markPrivacySeen();
                if (dialogCtx.mounted && Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
              },
            );
          },
        );
      },
    ).whenComplete(() {
      _privacyDialogOpen = false;
      if (!mounted) return;
      _markPrivacySeen();
    });
  }

  static Set<String> _sendersOf(List<ScoredEmail> emails) =>
      emails.map((e) => e.senderEmail.toLowerCase()).toSet();

  /// Tells the deck to slide this card back in. The deck reads the exit in the
  /// next frame only. If not, the card slides again when the deck opens again.
  void _slideBack(ScoredEmail email, TriageAction action) {
    _undoneExit = PendingCardExit(emailId: email.id, direction: action);
    WidgetsBinding.instance.addPostFrameCallback((_) => _undoneExit = null);
  }

  /// Emails that the user already moved out of the stack.
  Iterable<ScoredEmail> get _triagedEmails => [
        ..._savedForLater,
        ..._archivedEmails,
        ..._unsubEmails,
        ..._trashedEmails,
      ];

  void _removeFromTriaged(Set<String> ids) {
    List<ScoredEmail> without(List<ScoredEmail> emails) =>
        emails.where((e) => !ids.contains(e.id)).toList();
    _savedForLater = without(_savedForLater);
    _archivedEmails = without(_archivedEmails);
    _unsubEmails = without(_unsubEmails);
    _trashedEmails = without(_trashedEmails);
  }

  /// Updates the scores for the current muted senders, then sorts by tier.
  List<ScoredEmail> _sortStack(List<ScoredEmail> emails) =>
      EmailPriorityScorer.sortScoredByTierAndTime(
        defaultPriorityScorer.applyMutedSenders(emails, _mutedSenders.toSet()),
      );

  void _handleUnmute(String sender) {
    setState(() {
      _mutedSenders = _mutedSenders.where((a) => a != sender).toList();
      _activeEmails = _sortStack(_activeEmails);
    });
    _prefs?.setStringList(_keyMuted, _mutedSenders);
  }

  /// Puts [emails] back into [stack]. Each email goes in front of the email that
  /// came after it in [stackBefore]. An email that is not in [stackBefore] goes
  /// to the end.
  static List<ScoredEmail> _reinsert(
    List<ScoredEmail> stack,
    List<ScoredEmail> emails,
    List<ScoredEmail> stackBefore,
  ) {
    final waiting = {for (final e in emails) e.id: e};
    final result = stack.where((e) => !waiting.containsKey(e.id)).toList();
    var position = result.length;
    for (final before in stackBefore.reversed) {
      final email = waiting.remove(before.id);
      if (email != null) {
        result.insert(position, email);
      } else {
        final index = result.indexWhere((e) => e.id == before.id);
        if (index >= 0) position = index;
      }
    }
    return [...result, ...waiting.values];
  }

  /// Sends one Gmail change for each email. One failure does not stop the other
  /// changes.
  Future<(List<ScoredEmail> completed, List<ScoredEmail> failed, Object? error)>
      _syncEach(
    List<ScoredEmail> emails,
    Future<void> Function(ScoredEmail email, String gmailId) send,
  ) async {
    final failedIds = <String>{};
    Object? firstError;
    await runInSmallBatches(emails, (email) async {
      final gmailId = email.gmailId;
      if (gmailId == null) return;
      try {
        await send(email, gmailId);
      } catch (err) {
        failedIds.add(email.id);
        firstError ??= err;
      }
    });
    return (
      emails.where((e) => !failedIds.contains(e.id)).toList(),
      emails.where((e) => failedIds.contains(e.id)).toList(),
      firstError,
    );
  }

  Future<void> _executeBatchAction(
    List<ScoredEmail> emails,
    TriageAction action, {
    required bool isBulk,
  }) async {
    if (emails.isEmpty) return;
    final targetIds = emails.map((e) => e.id).toSet();
    final shouldSyncGmail = _sourceMode == DataSourceMode.gmail &&
        _syncGmailActions &&
        (action == TriageAction.done ||
            action == TriageAction.star ||
            action == TriageAction.unsub ||
            action == TriageAction.trash) &&
        emails.any((e) => e.gmailId != null);

    final session = _session;
    final stackBefore = _activeEmails;

    final existingMutedSet = _mutedSenders.toSet();
    final addedMuted = action == TriageAction.unsub
        ? _sendersOf(emails).difference(existingMutedSet)
        : <String>{};

    setState(() {
      _activeEmails =
          _activeEmails.where((e) => !targetIds.contains(e.id)).toList();
      if (_focusedEmailId != null && targetIds.contains(_focusedEmailId)) {
        _focusedEmailId = null;
      }
      _selectedIds = _selectedIds.difference(targetIds);

      if (action == TriageAction.done) {
        _archivedEmails = [
          ...emails,
          ..._archivedEmails.where((e) => !targetIds.contains(e.id)),
        ];
      } else if (action == TriageAction.star) {
        _archivedEmails = [
          ...emails.map(
            (e) => e.copyWith(item: e.item.copyWith(isStarred: true)),
          ),
          ..._archivedEmails.where((e) => !targetIds.contains(e.id)),
        ];
      } else if (action == TriageAction.later) {
        _savedForLater = [
          ...emails,
          ..._savedForLater.where((e) => !targetIds.contains(e.id)),
        ];
      } else if (action == TriageAction.trash) {
        _trashedEmails = [
          ...emails,
          ..._trashedEmails.where((e) => !targetIds.contains(e.id)),
        ];
      } else {
        _unsubEmails = [
          ...emails,
          ..._unsubEmails.where((e) => !targetIds.contains(e.id)),
        ];
        if (addedMuted.isNotEmpty) {
          _mutedSenders = [..._mutedSenders, ...addedMuted];
          final scored = defaultPriorityScorer.applyMutedSenders(
            _activeEmails,
            _mutedSenders.toSet(),
          );
          _activeEmails = [
            ...scored.where((e) => !e.isMuted),
            ...scored.where((e) => e.isMuted),
          ];
        }
      }
    });

    var completed = emails;
    var failed = const <ScoredEmail>[];
    Object? syncError;
    if (shouldSyncGmail) {
      (completed, failed, syncError) = await _syncEach(
        emails,
        (e, gmailId) => switch (action) {
          TriageAction.done => _gmailService.markAsRead(gmailId),
          TriageAction.star => _gmailService.starAndMarkAsRead(gmailId),
          TriageAction.trash => _gmailService.trashMessage(gmailId),
          _ => _gmailService.archiveMessage(gmailId),
        },
      );
      if (!mounted) return;
    }

    final completedMuted = addedMuted.intersection(_sendersOf(completed));
    final notMuted = addedMuted.difference(completedMuted);
    if (addedMuted.isNotEmpty) {
      // The muted senders do not belong to a session, so save them first.
      setState(() {
        _mutedSenders =
            _mutedSenders.where((a) => !notMuted.contains(a)).toList();
      });
      _prefs?.setStringList(_keyMuted, _mutedSenders);
    }
    if (session != _session) return;

    if (failed.isNotEmpty) {
      // Put back only the emails that failed, and the other emails from senders
      // that are not muted now. The user can swipe other cards and load more
      // emails while Gmail works.
      final failedById = {for (final e in failed) e.id: e};
      final failedIds = failedById.keys.toSet();
      setState(() {
        final moved = [
          for (final e in _triagedEmails)
            if (failedById.containsKey(e.id)) failedById[e.id]!,
          ..._activeEmails.where(
            (e) => notMuted.contains(e.senderEmail.toLowerCase()),
          ),
        ];
        _removeFromTriaged(failedIds);
        if (failed.length == 1) _slideBack(failed.first, action);
        _activeEmails = _reinsert(
          _activeEmails,
          defaultPriorityScorer.applyMutedSenders(
            moved,
            _mutedSenders.toSet(),
          ),
          stackBefore,
        );
      });
      if (completed.isEmpty) {
        _showToast('$syncError', ToastTone.unsub);
        return;
      }
    }

    final hitMilestone =
        action != TriageAction.later && _recordCleared(completed.length);
    final milestoneSuffix =
        hitMilestone ? ' · 10 cleared — solid session.' : '';

    setState(() {
      _history = [
        HistoryBatch(
          id: '${DateTime.now().microsecondsSinceEpoch}',
          emails: completed,
          action: action,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          syncedToGmail: shouldSyncGmail,
          addedMutedSenders: completedMuted.toList(),
        ),
        ..._history,
      ];
    });
    _prefetchVisibleBodies();
    _maybeLoadMoreGmail();

    if (failed.isNotEmpty) {
      _showToast(
        '${failed.length} of ${emails.length} emails did not change · $syncError$milestoneSuffix',
        ToastTone.unsub,
      );
    } else if (action == TriageAction.done) {
      _showToast(
        (isBulk
                ? 'Marked ${emails.length} ${emails.length == 1 ? 'email' : 'emails'} as read${shouldSyncGmail ? ' in Gmail' : ''}'
                : 'Marked as read · ${emails.first.senderName}${shouldSyncGmail ? ' (Gmail)' : ''}') +
            milestoneSuffix,
        ToastTone.done,
        canUndo: true,
      );
    } else if (action == TriageAction.star) {
      _showToast(
        (isBulk
                ? 'Starred & marked ${emails.length} ${emails.length == 1 ? 'email' : 'emails'} as read${shouldSyncGmail ? ' in Gmail' : ''}'
                : 'Starred & marked as read · ${emails.first.senderName}${shouldSyncGmail ? ' (Gmail)' : ''}') +
            milestoneSuffix,
        ToastTone.star,
        canUndo: true,
      );
    } else if (action == TriageAction.later) {
      _showToast(
        isBulk
            ? 'Saved ${emails.length} locally for Later'
            : 'Saved for Later · ${emails.first.senderName}',
        ToastTone.later,
        canUndo: true,
      );
    } else if (action == TriageAction.trash) {
      _showToast(
        (isBulk
                ? 'Moved ${emails.length} ${emails.length == 1 ? 'email' : 'emails'} to Trash'
                : 'Moved to Trash · ${emails.first.senderName}${shouldSyncGmail ? ' (Gmail)' : ''}') +
            milestoneSuffix,
        ToastTone.unsub,
        canUndo: true,
      );
    } else {
      final unsubUrl = !isBulk ? emails.first.unsubscribeUrl : null;
      final senderCount = _sendersOf(emails).length;
      _showToast(
        (isBulk
                ? 'Muted $senderCount ${senderCount == 1 ? 'sender' : 'senders'}'
                : 'Muted · ${emails.first.senderName}') +
            milestoneSuffix,
        ToastTone.unsub,
        canUndo: true,
        actionLabel: unsubUrl != null ? 'Unsub link' : null,
        actionHref: unsubUrl,
      );
    }
  }

  Future<void> _handleBulkAction(
    TriageAction action,
    List<String> targetIds,
  ) async {
    final idSet = targetIds.toSet();
    final batch = _activeEmails.where((e) => idSet.contains(e.id)).toList();
    if (batch.isEmpty) return;

    if (_sourceMode == DataSourceMode.gmail &&
        _syncGmailActions &&
        (action == TriageAction.done ||
            action == TriageAction.unsub ||
            action == TriageAction.trash)) {
      final session = _session;
      final senderCount = _sendersOf(batch).length;
      final emails = batch.length == 1 ? 'email' : 'emails';
      final senders = senderCount == 1 ? 'sender' : 'senders';
      final (title, description, confirmLabel, icon) = switch (action) {
        TriageAction.done => (
            'Mark ${batch.length} Gmail $emails as read?',
            'This removes the UNREAD label in your Gmail account while keeping them in your Inbox. You can Undo right afterward.',
            'Mark as Read',
            Icons.mark_email_read_outlined,
          ),
        TriageAction.trash => (
            'Move ${batch.length} Gmail $emails to Trash?',
            'This moves these messages to your Gmail Trash. You can Undo right afterward.',
            'Move to Trash',
            Icons.delete_outline_rounded,
          ),
        _ => (
            'Archive ${batch.length} $emails & mute $senderCount $senders?',
            'This removes the INBOX label from these messages in Gmail. New mail from their senders goes to Low Priority in Siftor. You can unmute a sender in Settings.',
            'Archive & Mute',
            Icons.volume_off_outlined,
          ),
      };
      final ok = await showSiftorConfirmDialog(
        context: context,
        title: title,
        description: description,
        confirmLabel: confirmLabel,
        icon: icon,
        isDanger: action != TriageAction.done,
      );
      if (!ok || !mounted || session != _session) return;
    }

    await _executeBatchAction(batch, action, isBulk: true);
  }

  void _triggerButtonSwipe(TriageAction action) {
    final cards = _stackCards;
    if (cards.isEmpty || _pendingExit != null) return;
    setState(() {
      _pendingExit = PendingCardExit(emailId: cards.first.id, direction: action);
    });
  }

  Future<void> _handleUndo() async {
    if (_history.isEmpty || _pendingExit != null || _isUndoing) return;
    final last = _history.first;
    final session = _session;

    var restored = last.emails;
    var failed = const <ScoredEmail>[];
    Object? syncError;
    if (last.syncedToGmail) {
      setState(() => _isUndoing = true);
      (restored, failed, syncError) = await _syncEach(
        last.emails,
        (e, gmailId) => switch (last.action) {
          // Do not mark an email as unread if the user read it before.
          TriageAction.done => e.item.isUnread
              ? _gmailService.markAsUnread(gmailId)
              : Future<void>.value(),
          TriageAction.star => _gmailService.restoreStarAndReadState(
              gmailId,
              wasStarred: e.item.isStarred,
              wasUnread: e.item.isUnread,
            ),
          TriageAction.trash => _gmailService.untrashMessage(gmailId),
          _ => _gmailService.unarchiveMessage(gmailId),
        },
      );
      if (!mounted) return;
      setState(() => _isUndoing = false);
      if (session != _session) return;
      if (restored.isEmpty) {
        _showToast('$syncError', ToastTone.unsub);
        return;
      }
    }

    final restoredIds = restored.map((e) => e.id).toSet();
    final unmuted = last.addedMutedSenders.toSet().difference(
          _sendersOf(failed),
        );
    if (last.action != TriageAction.later) {
      _recordCleared(-restored.length);
    }
    setState(() {
      // Find the batch by its ID. A swipe during the request adds a new batch
      // in front of it.
      _history = [
        for (final batch in _history)
          if (batch.id != last.id)
            batch
          else if (failed.isNotEmpty)
            batch.withEmails(failed),
      ];
      _removeFromTriaged(restoredIds);
      _mutedSenders =
          _mutedSenders.where((a) => !unmuted.contains(a)).toList();

      if (last.fromSaved) {
        _savedForLater = [...restored, ..._savedForLater];
      } else {
        _activeEmails = _sortStack([
          ...restored,
          ..._activeEmails.where((e) => !restoredIds.contains(e.id)),
        ]);
        _focusedEmailId = restored.length == 1 ? restored.first.id : null;
        // A reply does not swipe the card, so there is no exit to reverse.
        if (restored.length == 1 && last.action != TriageAction.replied) {
          _slideBack(restored.first, last.action);
        }
      }
    });
    _prefs?.setStringList(_keyMuted, _mutedSenders);
    _prefetchVisibleBodies();

    if (failed.isNotEmpty) {
      _showToast(
        'Restored ${restored.length} of ${last.emails.length} · $syncError',
        ToastTone.unsub,
      );
    } else if (last.fromSaved) {
      _showToast(
        'Restored to Later · ${restored.first.senderName}',
        ToastTone.neutral,
      );
    } else if (restored.length == 1) {
      _showToast('Restored · ${restored.first.senderName}', ToastTone.neutral);
    } else {
      _showToast('Restored ${restored.length} emails', ToastTone.neutral);
    }
  }

  Future<void> _openVoiceReply(bool autoRecord) async {
    final cards = _stackCards;
    if (cards.isEmpty) return;
    final email = cards.first;
    final isLive = email.source == DataSourceMode.gmail;
    // Stop here, before the user writes a draft that Siftor cannot send.
    if (isLive && !_syncGmailActions) {
      _showToast(_syncOffMessage, ToastTone.unsub);
      return;
    }
    if (_sendingReplyIds.contains(email.id)) {
      _showToast('Your reply is on its way', ToastTone.neutral);
      return;
    }
    final session = _session;
    final isSent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VoiceReplySheet(
        email: email,
        autoStartRecording: autoRecord && !isLive,
        onSendReply: _handleSendReply,
        signatureName: _gmailService.displayName,
        initialDraft: _replyDrafts[email.id],
        onDraftChanged: (draft) {
          if (session != _session) return;
          if (draft.note.trim().isEmpty && draft.text.trim().isEmpty) {
            _replyDrafts.remove(email.id);
          } else {
            _replyDrafts[email.id] = draft;
          }
        },
      ),
    );
    // A tap outside the sheet closes it. Tell the user that the text is safe.
    if (mounted && isSent != true && _replyDrafts.containsKey(email.id)) {
      _showDraftKept(email);
    }
  }

  void _showDraftKept(ScoredEmail email) =>
      _showToast('Draft kept · ${email.senderName}', ToastTone.neutral);

  Future<void> _handleSendReply(ScoredEmail email, String draft) async {
    final isLive = email.source == DataSourceMode.gmail;
    final session = _session;
    var archivedInGmail = false;

    if (isLive) {
      if (!_syncGmailActions || email.gmailId == null) {
        _showToast(_syncOffMessage, ToastTone.unsub);
        return;
      }
      if (_sendingReplyIds.contains(email.id)) return;
      // The reply sheet is closed now. Keep the text until Gmail accepts it.
      _replyDrafts[email.id] = (
        note: _replyDrafts[email.id]?.note ?? '',
        text: draft,
      );
      final to = email.item.replyAddress;
      final ok = await showSiftorConfirmDialog(
        context: context,
        title: 'Send reply to ${email.senderName}?',
        description:
            'From: ${_gmailEmail ?? 'your Gmail account'}\n'
            'To: $to\n\n'
            '${to == email.senderEmail ? '' : 'The sender, ${email.senderEmail}, asks for replies at this different address.\n\n'}'
            'Siftor will send this reply and archive the original message.',
        preview: draft,
        icon: Icons.outgoing_mail,
        confirmLabel: 'Send Reply',
      );
      if (!mounted || session != _session) return;
      if (!ok) {
        _showDraftKept(email);
        return;
      }
      _sendingReplyIds.add(email.id);
      try {
        await _gmailService.sendReply(
          to: to,
          subject: email.subject,
          body: draft,
          threadId: email.threadId,
          messageIdHeader: email.item.messageIdHeader,
          referencesHeader: email.item.referencesHeader,
        );
      } catch (err) {
        _sendingReplyIds.remove(email.id);
        if (mounted) _showToast('$err', ToastTone.unsub);
        return;
      }
      _replyDrafts.remove(email.id);
      // Gmail accepted the reply. An archive failure must not look like a send
      // failure, because the user could then send the reply again.
      try {
        await _gmailService.archiveMessage(email.gmailId!);
        archivedInGmail = true;
      } catch (_) {
        archivedInGmail = false;
      } finally {
        _sendingReplyIds.remove(email.id);
      }
    } else {
      _replyDrafts.remove(email.id);
    }

    if (!mounted) return;
    if (session != _session) {
      _showToast('Sent via Gmail to ${email.senderName}', ToastTone.done);
      return;
    }
    setState(() {
      _activeEmails = _activeEmails.where((e) => e.id != email.id).toList();
      if (_focusedEmailId == email.id) _focusedEmailId = null;
      _archivedEmails = [
        email,
        ..._archivedEmails.where((e) => e.id != email.id),
      ];
      if (!isLive) {
        _history = [
          HistoryBatch(
            id: '${DateTime.now().microsecondsSinceEpoch}',
            emails: [email],
            action: TriageAction.replied,
            timestamp: DateTime.now().millisecondsSinceEpoch,
            replyPreview: draft,
          ),
          ..._history,
        ];
      } else {
        // An older batch can contain this email, for example after Later. Undo
        // must not return an email with a sent reply to the stack.
        _history = [
          for (final batch in _history)
            if (batch.emails.any((e) => e.id != email.id))
              batch.withEmails(
                batch.emails.where((e) => e.id != email.id).toList(),
              ),
        ];
      }
    });
    _prefetchVisibleBodies();
    _maybeLoadMoreGmail();

    final hitMilestone = _recordCleared(1);
    final milestoneSuffix =
        hitMilestone ? ' · 10 cleared — solid session.' : '';
    _showToast(
      (!isLive
              ? 'Demo reply to ${email.senderName} · Nothing was sent'
              : archivedInGmail
                  ? 'Sent via Gmail to ${email.senderName}'
                  : 'Sent to ${email.senderName} · Still in your Gmail inbox') +
          milestoneSuffix,
      ToastTone.done,
      canUndo: !isLive,
    );
  }

  void _handleMoveSavedToStack(ScoredEmail email) {
    setState(() {
      _savedForLater = _savedForLater.where((e) => e.id != email.id).toList();
      _activeEmails = _sortStack([
        email,
        ..._activeEmails.where((e) => e.id != email.id),
      ]);
      _focusedEmailId = email.id;
      _viewMode = ViewMode.stack;
    });
    _prefetchVisibleBodies();
    _showToast('Moved to Stack · ${email.senderName}', ToastTone.neutral);
  }

  Future<void> _handleOpenAttachment(
    ScoredEmail email,
    EmailAttachment attachment,
  ) async {
    if (_loadingAttachmentIds.contains(attachment.attachmentId)) return;
    if (email.source == DataSourceMode.demo) {
      _showToast(
        'Demo attachment · Connect Gmail to open real files',
        ToastTone.neutral,
      );
      return;
    }
    if (email.gmailId == null) {
      _showToast('Attachment unavailable', ToastTone.unsub);
      return;
    }

    setState(() => _loadingAttachmentIds.add(attachment.attachmentId));
    try {
      final bytes = await _gmailService.fetchAttachmentBytes(
        email.gmailId!,
        attachment.attachmentId,
      );
      final error = await saveAndOpenAttachment(
        filename: attachment.filename,
        mimeType: attachment.mimeType,
        bytes: bytes,
      );
      if (error != null && mounted) {
        _showToast(error, ToastTone.unsub);
      }
    } catch (err) {
      if (mounted) {
        _showToast('Could not open ${attachment.filename}: $err', ToastTone.unsub);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingAttachmentIds.remove(attachment.attachmentId));
      }
    }
  }

  Future<void> _handleToggleStar(
    ScoredEmail email, {
    bool showToast = false,
  }) async {
    final nextStarred = !email.isStarred;
    void applyStar(bool starred) {
      ScoredEmail update(ScoredEmail e) => e.id == email.id
          ? e.copyWith(item: e.item.copyWith(isStarred: starred))
          : e;
      _activeEmails = _activeEmails.map(update).toList();
      _savedForLater = _savedForLater.map(update).toList();
      _archivedEmails = _archivedEmails.map(update).toList();
      _unsubEmails = _unsubEmails.map(update).toList();
      _trashedEmails = _trashedEmails.map(update).toList();
    }

    setState(() => applyStar(nextStarred));

    final session = _session;
    final shouldSync = _sourceMode == DataSourceMode.gmail &&
        _syncGmailActions &&
        email.gmailId != null;
    if (showToast) {
      _showToast(
        nextStarred
            ? 'Starred · ${email.senderName}${shouldSync ? ' (Gmail)' : ''}'
            : 'Removed star · ${email.senderName}${shouldSync ? ' (Gmail)' : ''}',
        ToastTone.star,
      );
    }
    if (shouldSync) {
      try {
        await _gmailService.toggleStar(email.gmailId!, nextStarred);
      } catch (err) {
        if (!mounted || session != _session) return;
        setState(() => applyStar(!nextStarred));
        _showToast('$err', ToastTone.unsub);
      }
    }
  }

  Future<void> _handleArchiveSaved(ScoredEmail email) async {
    final session = _session;
    final shouldSync = _sourceMode == DataSourceMode.gmail &&
        _syncGmailActions &&
        email.gmailId != null;
    if (shouldSync) {
      try {
        await _gmailService.markAsRead(email.gmailId!);
      } catch (err) {
        if (mounted) _showToast('$err', ToastTone.unsub);
        return;
      }
    }
    if (!mounted || session != _session) return;
    // A second tap can arrive before the first request ends.
    if (!_savedForLater.any((e) => e.id == email.id)) return;
    setState(() {
      _savedForLater = _savedForLater.where((e) => e.id != email.id).toList();
      _archivedEmails = [
        email,
        ..._archivedEmails.where((e) => e.id != email.id),
      ];
      _history = [
        HistoryBatch(
          id: '${DateTime.now().microsecondsSinceEpoch}',
          emails: [email],
          action: TriageAction.done,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          syncedToGmail: shouldSync,
          fromSaved: true,
        ),
        ..._history,
      ];
    });
    final hitMilestone = _recordCleared(1);
    final milestoneSuffix =
        hitMilestone ? ' · 10 cleared — solid session.' : '';
    _showToast(
      'Marked as read · ${email.senderName}${shouldSync ? ' (Gmail)' : ''}$milestoneSuffix',
      ToastTone.done,
      canUndo: true,
    );
  }

  void _switchView(ViewMode next) {
    HapticFeedback.selectionClick();
    setState(() {
      if (next != ViewMode.list) _selectedIds = <String>{};
      if (next != ViewMode.stack) _pendingExit = null;
      _viewMode = next;
    });
  }

  /// The Back button clears the selection first. Then it shows the stack.
  void _handleBack() {
    if (_viewMode == ViewMode.list && _selectedIds.isNotEmpty) {
      setState(() => _selectedIds = <String>{});
    } else {
      _switchView(ViewMode.stack);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showGestureGuide && _viewMode == ViewMode.stack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_showGestureGuide) {
          setState(() => _showGestureGuide = false);
          return;
        }
        _handleBack();
      },
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final c = SiftorColors.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final stackCards = _stackCards;
    final cleared =
        _archivedEmails.length + _unsubEmails.length + _trashedEmails.length;
    final muted = _unsubEmails.length;
    final minutesSaved =
        cleared == 0 ? 0 : math.max(1, ((cleared * 28 + muted * 45) / 60).round());
    final showBulkBar = _viewMode == ViewMode.list && _selectedIds.isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: widget.isDarkMode
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: c.background,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: c.background,
            ),
      child: Scaffold(
        backgroundColor: c.background,
        // Each view adds the bottom inset itself, so that a list can scroll
        // behind the navigation bar.
        body: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  Column(
                    children: [
                      // Sticky Editorial Top App Bar
                      Container(
                        decoration: BoxDecoration(
                          color: c.background,
                          border: Border(
                            bottom: BorderSide(color: c.border, width: 1),
                          ),
                        ),
                        // The controls include their 48 px touch areas, so this
                        // padding is small.
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 5),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Siftor',
                                    style: SiftorTypography.serif(
                                      size: 27,
                                      height: 1.0,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ),
                                if (_isSignedIn) ...[
                                  // Saved for Later toggle with count
                                  _HeaderButton(
                                    tooltip: _savedForLater.isEmpty
                                        ? 'Saved for later'
                                        : 'Saved for later, ${_savedForLater.length}',
                                    icon: Icons.schedule_rounded,
                                    count: _savedForLater.length,
                                    active: _viewMode == ViewMode.saved
                                        ? (tint: c.later, icon: c.laterText)
                                        : null,
                                    onTap: () => _switchView(
                                      _viewMode == ViewMode.saved
                                          ? ViewMode.stack
                                          : ViewMode.saved,
                                    ),
                                  ),
                                ],
                                // Light / Dark mode toggle
                                _HeaderButton(
                                  tooltip: widget.isDarkMode
                                      ? 'Use light mode'
                                      : 'Use dark mode',
                                  icon: widget.isDarkMode
                                      ? Icons.wb_sunny_outlined
                                      : Icons.dark_mode_outlined,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    widget.onToggleTheme();
                                  },
                                ),
                                // Zero-Server Privacy & Gmail Settings
                                _HeaderButton(
                                  tooltip: 'Privacy and Gmail settings',
                                  icon: Icons.verified_user_outlined,
                                  isLast: true,
                                  active: _isSignedIn
                                      ? (tint: c.done, icon: c.doneText)
                                      : null,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    _openPrivacyModal();
                                  },
                                ),
                              ],
                            ),
                            if (_isSignedIn)
                              // Full-width segmented STACK | LIST toggle
                              _ViewToggle(mode: _viewMode, onChanged: _switchView),
                          ],
                        ),
                      ),

                      // Main Content Stage
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 340),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            final isLoading =
                                child.key == const ValueKey('loading') ||
                                child.key == const ValueKey('restoring');
                            if (isLoading) {
                              return FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.94, end: 1.0)
                                      .animate(animation),
                                  child: child,
                                ),
                              );
                            }
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.035),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.975, end: 1.0)
                                      .animate(animation),
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: _isRestoringSession
                              ? const SiftorLoadingView(
                                  key: ValueKey('restoring'),
                                  statusLabel: 'RESTORING SESSION...',
                                  subtitle: 'Reconnecting to your Gmail inbox',
                                )
                              : _isLoadingGmail
                                  ? const SiftorLoadingView(
                                      key: ValueKey('loading'),
                                    )
                                  : !_isSignedIn
                                      ? KeyedSubtree(
                                          key: const ValueKey('connect'),
                                          child: ConnectGmailView(
                                            isConnecting: _isConnectingGmail,
                                            errorMessage: _gmailError,
                                            onConnect: _connectGmailInteractive,
                                          ),
                                        )
                                      : _viewMode == ViewMode.saved
                                          ? KeyedSubtree(
                                              key: const ValueKey('saved'),
                                              child: SavedLaterView(
                                                items: _savedForLater,
                                                onMoveToStack:
                                                    _handleMoveSavedToStack,
                                                onArchive: _handleArchiveSaved,
                                                onBackToStack: () =>
                                                    _switchView(ViewMode.stack),
                                              ),
                                            )
                                          : _activeEmails.isEmpty &&
                                                  !_hasMoreGmail
                                              ? KeyedSubtree(
                                                  key: const ValueKey('zero'),
                                                  child: InboxZeroView(
                                                    sourceMode: _sourceMode,
                                                    emailsCleared: cleared,
                                                    newslettersMuted: muted,
                                                    estimatedMinutesSaved:
                                                        minutesSaved,
                                                    savedCount:
                                                        _savedForLater.length,
                                                    onRefreshGmail:
                                                        _refreshGmail,
                                                    onOpenSaved: () =>
                                                        _switchView(
                                                            ViewMode.saved),
                                                    onUndo: _history.isEmpty ||
                                                            _isUndoing
                                                        ? null
                                                        : _handleUndo,
                                                  ),
                                                )
                                  : _activeEmails.isEmpty
                                      ? _isLoadingMore
                                          ? const SiftorLoadingView(
                                              key: ValueKey('loading_more'),
                                              statusLabel:
                                                  'LOADING NEXT BATCH...',
                                              subtitle:
                                                  'Fetching more unread mail from Gmail',
                                            )
                                          : Center(
                                              key: const ValueKey('retry_more'),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(24),
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      'More emails are waiting in Gmail',
                                                      style: SiftorTypography
                                                          .serif(
                                                        size: 24,
                                                        color: c.textPrimary,
                                                      ),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                    const SizedBox(height: 14),
                                                    Material(
                                                      color: c.accent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      child: InkWell(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        onTap: () =>
                                                            _maybeLoadMoreGmail(
                                                          force: true,
                                                        ),
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 20,
                                                            vertical: 11,
                                                          ),
                                                          child: Text(
                                                            'LOAD NEXT $_gmailPageSize',
                                                            style:
                                                                SiftorTypography
                                                                    .mono(
                                                              size: 11,
                                                              weight: FontWeight
                                                                  .w600,
                                                              color: SiftorColors
                                                                  .paperOffWhite,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            )
                                      : _viewMode == ViewMode.list
                                          ? KeyedSubtree(
                                              key: const ValueKey('list'),
                                              child: ListViewPanel(
                                                emails: _activeEmails,
                                                searchQuery: _listSearchQuery,
                                                onSearchQueryChange: (q) =>
                                                    setState(() =>
                                                        _listSearchQuery = q),
                                                selectedIds: _selectedIds,
                                                onToggleSelect: (id) {
                                                  setState(() {
                                                    final next = Set<String>.from(
                                                        _selectedIds);
                                                    if (!next.remove(id)) {
                                                      next.add(id);
                                                    }
                                                    _selectedIds = next;
                                                  });
                                                },
                                                onSetSelectedIds: (ids) =>
                                                    setState(() =>
                                                        _selectedIds = ids),
                                                onClearSelection: () =>
                                                    setState(() =>
                                                        _selectedIds =
                                                            <String>{}),
                                                onOpenInStack: (email) {
                                                  setState(() {
                                                    _selectedIds = <String>{};
                                                    _focusedEmailId = email.id;
                                                    _viewMode = ViewMode.stack;
                                                  });
                                                  _prefetchVisibleBodies();
                                                },
                                                onBulkAction: _handleBulkAction,
                                                onToggleStar: _handleToggleStar,
                                                onTrash: (email) =>
                                                    _executeBatchAction(
                                                  [email],
                                                  TriageAction.trash,
                                                  isBulk: false,
                                                ),
                                                isLoadingMore: _isLoadingMore,
                                                hasMore: _nextPageToken != null,
                                                pageSize: _gmailPageSize,
                                                onLoadMore: () =>
                                                    _maybeLoadMoreGmail(
                                                  force: true,
                                                ),
                                                onBackToStack: () =>
                                                    _switchView(ViewMode.stack),
                                                onNearBottom: () =>
                                                    _maybeLoadMoreGmail(
                                                        force: true),
                                              ),
                                            )
                                          : KeyedSubtree(
                                              key: const ValueKey('deck'),
                                              child: Padding(
                                                padding: EdgeInsets.fromLTRB(
                                                  14,
                                                  14,
                                                  14,
                                                  16 + bottomInset,
                                                ),
                                                child: Column(
                                                  children: [
                                                    Expanded(
                                                      child: Center(
                                                        child: ConstrainedBox(
                                                          constraints:
                                                              const BoxConstraints(
                                                            maxWidth: 440,
                                                          ),
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                              bottom:
                                                                  SwipeCardDeck
                                                                      .peekExtent,
                                                            ),
                                                            child:
                                                                SwipeCardDeck(
                                                              cards: stackCards,
                                                              pendingExit:
                                                                  _pendingExit,
                                                              undoneExit:
                                                                  _undoneExit,
                                                              onUnsub: (_) =>
                                                                  _triggerButtonSwipe(
                                                                TriageAction
                                                                    .unsub,
                                                              ),
                                                              onOpenAttachment:
                                                                  _handleOpenAttachment,
                                                              loadingAttachmentIds:
                                                                  _loadingAttachmentIds,
                                                              onSwipeCommit:
                                                                  (email,
                                                                      action) {
                                                                _executeBatchAction(
                                                                  [email],
                                                                  action,
                                                                  isBulk: false,
                                                                );
                                                              },
                                                              onClearPendingExit:
                                                                  () {
                                                                if (mounted) {
                                                                  setState(() =>
                                                                      _pendingExit =
                                                                          null);
                                                                }
                                                              },
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 14),
                                                    ConstrainedBox(
                                                      constraints:
                                                          const BoxConstraints(
                                                        maxWidth: 440,
                                                      ),
                                                      child: BottomActionBar(
                                                        canUndo: _history
                                                                .isNotEmpty &&
                                                            _pendingExit ==
                                                                null &&
                                                            !_isUndoing,
                                                        hasActiveCard:
                                                            stackCards
                                                                .isNotEmpty,
                                                        onUndo: _handleUndo,
                                                        onAction:
                                                            _triggerButtonSwipe,
                                                        onOpenVoiceReply:
                                                            _openVoiceReply,
                                                        voiceEnabled: false,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                    ),
                  ),
                ],
              ),

              // Floating non-blocking Toast positioned above bottom controls
              Positioned(
                left: 16,
                right: 16,
                bottom: bottomInset +
                    (showBulkBar
                        ? 122
                        : (_viewMode == ViewMode.stack &&
                                _activeEmails.isNotEmpty)
                            ? 86
                            : 18),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  reverseDuration: const Duration(milliseconds: 140),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [...previous, ?current],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.3),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _toast == null
                      ? const SizedBox.shrink()
                      : ToastBanner(
                          key: ValueKey(_toast!.id),
                          toast: _toast!,
                          onUndo: _history.isNotEmpty ? _handleUndo : null,
                        ),
                ),
              ),
            ],
          ),
        ),
            if (_showGestureGuide)
              GestureGuideOverlay(
                onDismiss: () {
                  if (mounted) {
                    setState(() => _showGestureGuide = false);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active,
    this.count = 0,
    this.isLast = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  /// The colors of the active state, or null if the button is not active.
  final ({Color tint, Color icon})? active;
  final int count;

  /// The last button has no touch area on its right, so that its box aligns
  /// with the view below it.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return SiftorIconButton(
      tooltip: tooltip,
      selected: active != null,
      inset: EdgeInsets.fromLTRB(6, 6, isLast ? 0 : 6, 6),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      background: active?.tint.withValues(alpha: 0.13) ?? c.surface,
      borderColor: active?.tint.withValues(alpha: 0.45) ?? c.border,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: active?.icon ?? c.textMuted),
          if (count > 0) ...[
            const SizedBox(width: 5),
            Text(
              '$count',
              style: SiftorTypography.mono(
                size: 10.5,
                weight: FontWeight.w600,
                letterSpacing: 0,
                color: c.laterText,
                tabular: true,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The STACK and LIST tabs. The Saved view selects no tab.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.mode, required this.onChanged});

  final ViewMode mode;
  final ValueChanged<ViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return SizedBox(
      height: 48,
      child: Stack(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 5),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: c.border, width: 1),
            ),
            child: AnimatedOpacity(
              opacity: mode == ViewMode.saved ? 0 : 1,
              duration: const Duration(milliseconds: 160),
              child: AnimatedAlign(
                alignment: mode == ViewMode.list
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _SegmentTab(
                    icon: Icons.layers_outlined,
                    label: 'STACK',
                    active: mode == ViewMode.stack,
                    onTap: () => onChanged(ViewMode.stack),
                  ),
                ),
                Expanded(
                  child: _SegmentTab(
                    icon: Icons.view_list_outlined,
                    label: 'LIST',
                    active: mode == ViewMode.list,
                    onTap: () => onChanged(ViewMode.list),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: active,
        child: Material(
          type: MaterialType.transparency,
          child: InsetInkWell(
            inset: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(
                end: active ? SiftorColors.paperOffWhite : c.textMuted,
              ),
              duration: const Duration(milliseconds: 180),
              builder: (_, color, _) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: SiftorTypography.mono(
                      size: 10.5,
                      weight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
