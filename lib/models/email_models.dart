import 'package:material_ui/material_ui.dart';

enum PriorityTone {
  human,
  replied,
  urgent,
  important,
  general,
  newsletter,
  promo,
  muted,
}

enum TriageAction {
  done,
  later,
  unsub,
  trash,
  star,
  replied,
}

enum ViewMode {
  stack,
  list,
  saved,
}

enum DataSourceMode {
  demo,
  gmail,
}

enum ToastTone {
  neutral,
  done,
  later,
  unsub,
  star,
}

class EmailBodyLink {
  const EmailBodyLink({
    required this.start,
    required this.end,
    required this.url,
  });

  final int start;
  final int end;
  final String url;
}

class EmailAttachment {
  const EmailAttachment({
    required this.filename,
    required this.mimeType,
    required this.size,
    required this.attachmentId,
    this.contentId,
    this.isInline = false,
  });

  final String filename;
  final String mimeType;
  final int size;
  final String attachmentId;
  final String? contentId;
  final bool isInline;

  /// Human-readable file size (e.g., `842 B`, `42 KB`, `1.4 MB`).
  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).round()} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class EmailItem {
  const EmailItem({
    required this.id,
    required this.senderName,
    required this.senderEmail,
    required this.avatarInitials,
    required this.avatarColor,
    required this.timestamp,
    required this.receivedAt,
    required this.subject,
    required this.body,
    this.bodyHtml,
    this.bodyLinks = const [],
    this.attachments = const [],
    this.isFullBodyLoaded = true,
    required this.isKnownContact,
    required this.hasRepliedBefore,
    required this.hasUnsubscribeHeader,
    this.hasBulkHeader = false,
    this.isTimeSensitive = false,
    this.isSenderAuthenticated = false,
    this.isStarred = false,
    this.isUnread = false,
    required this.suggestedVoiceNote,
    this.source = DataSourceMode.demo,
    this.gmailId,
    this.threadId,
    this.replyTo,
    this.messageIdHeader,
    this.referencesHeader,
    this.unsubscribeUrl,
  });

  final String id;
  final String senderName;
  final String senderEmail;
  final String avatarInitials;
  final Color avatarColor;
  final String timestamp;
  final int receivedAt;
  final String subject;
  final String body;
  final String? bodyHtml;
  final List<EmailBodyLink> bodyLinks;
  final List<EmailAttachment> attachments;

  /// False when Gmail fetched only headers/snippet (`format: 'metadata'`) and
  /// the full MIME body/HTML/attachments have not been loaded yet.
  final bool isFullBodyLoaded;
  final bool isKnownContact;
  final bool hasRepliedBefore;
  final bool hasUnsubscribeHeader;
  final bool hasBulkHeader;
  final bool isTimeSensitive;

  /// True if Gmail confirmed with DMARC that the From domain is genuine.
  /// This value does not mean that the sender is honest.
  final bool isSenderAuthenticated;
  final bool isStarred;

  /// True if the message had the Gmail UNREAD label when Siftor loaded it.
  final bool isUnread;
  final String suggestedVoiceNote;
  final DataSourceMode source;
  final String? gmailId;
  final String? threadId;

  /// The Reply-To address, if it is different from [senderEmail].
  final String? replyTo;

  /// The Message-ID and References headers. A reply needs them to stay in the
  /// same conversation in the mail app of the recipient.
  final String? messageIdHeader;
  final String? referencesHeader;
  final String? unsubscribeUrl;

  /// The address that receives a reply to this email.
  String get replyAddress => replyTo ?? senderEmail;

  EmailItem copyWith({
    String? body,
    String? bodyHtml,
    List<EmailBodyLink>? bodyLinks,
    List<EmailAttachment>? attachments,
    bool? isFullBodyLoaded,
    bool? isStarred,
    bool? hasRepliedBefore,
  }) =>
      EmailItem(
        id: id,
        senderName: senderName,
        senderEmail: senderEmail,
        avatarInitials: avatarInitials,
        avatarColor: avatarColor,
        timestamp: timestamp,
        receivedAt: receivedAt,
        subject: subject,
        body: body ?? this.body,
        bodyHtml: bodyHtml ?? this.bodyHtml,
        bodyLinks: bodyLinks ?? this.bodyLinks,
        attachments: attachments ?? this.attachments,
        isFullBodyLoaded: isFullBodyLoaded ?? this.isFullBodyLoaded,
        isKnownContact: isKnownContact,
        hasRepliedBefore: hasRepliedBefore ?? this.hasRepliedBefore,
        hasUnsubscribeHeader: hasUnsubscribeHeader,
        hasBulkHeader: hasBulkHeader,
        isTimeSensitive: isTimeSensitive,
        isSenderAuthenticated: isSenderAuthenticated,
        isStarred: isStarred ?? this.isStarred,
        isUnread: isUnread,
        suggestedVoiceNote: suggestedVoiceNote,
        source: source,
        gmailId: gmailId,
        threadId: threadId,
        replyTo: replyTo,
        messageIdHeader: messageIdHeader,
        referencesHeader: referencesHeader,
        unsubscribeUrl: unsubscribeUrl,
      );
}

class PriorityResult {
  const PriorityResult({
    required this.tier,
    required this.tierName,
    required this.score,
    required this.label,
    required this.tone,
    required this.reasons,
  });

  final int tier; // 1, 2, or 3
  final String tierName;
  final int score;
  final String label;
  final PriorityTone tone;
  final List<String> reasons;
}

class ScoredEmail {
  const ScoredEmail({
    required this.item,
    required this.priority,
  });

  final EmailItem item;
  final PriorityResult priority;

  String get id => item.id;
  String get senderName => item.senderName;
  String get senderEmail => item.senderEmail;
  String get avatarInitials => item.avatarInitials;
  Color get avatarColor => item.avatarColor;
  String get timestamp => item.timestamp;
  int get receivedAt => item.receivedAt;
  String get subject => item.subject;
  String get body => item.body;
  String? get bodyHtml => item.bodyHtml;
  List<EmailBodyLink> get bodyLinks => item.bodyLinks;
  List<EmailAttachment> get attachments => item.attachments;
  bool get isFullBodyLoaded => item.isFullBodyLoaded;
  bool get isStarred => item.isStarred;
  String get suggestedVoiceNote => item.suggestedVoiceNote;
  DataSourceMode get source => item.source;
  String? get gmailId => item.gmailId;
  String? get threadId => item.threadId;
  String? get unsubscribeUrl => item.unsubscribeUrl;
  bool get isMuted => priority.tone == PriorityTone.muted;

  ScoredEmail copyWith({EmailItem? item}) => ScoredEmail(
        item: item ?? this.item,
        priority: priority,
      );
}

class HistoryBatch {
  const HistoryBatch({
    required this.id,
    required this.emails,
    required this.action,
    required this.timestamp,
    this.replyPreview,
    this.syncedToGmail = false,
    this.fromSaved = false,
    this.addedMutedSenders = const [],
  });

  final String id;
  final List<ScoredEmail> emails;
  final TriageAction action;
  final int timestamp;
  final String? replyPreview;
  final bool syncedToGmail;
  final bool fromSaved;
  final List<String> addedMutedSenders;

  HistoryBatch withEmails(List<ScoredEmail> emails) => HistoryBatch(
        id: id,
        emails: emails,
        action: action,
        timestamp: timestamp,
        replyPreview: replyPreview,
        syncedToGmail: syncedToGmail,
        fromSaved: fromSaved,
        addedMutedSenders: addedMutedSenders,
      );

  Map<String, dynamic> toDemoJson() => {
        'id': id,
        'emailIds': emails.map((e) => e.id).toList(),
        'action': action.name,
        'timestamp': timestamp,
        if (replyPreview != null) 'replyPreview': replyPreview,
        if (fromSaved) 'fromSaved': true,
        if (addedMutedSenders.isNotEmpty) 'addedMutedSenders': addedMutedSenders,
      };
}

class ToastMessage {
  const ToastMessage({
    required this.id,
    required this.text,
    required this.tone,
    this.canUndo = false,
    this.actionLabel,
    this.actionHref,
  });

  final String id;
  final String text;
  final ToastTone tone;
  final bool canUndo;
  final String? actionLabel;
  final String? actionHref;
}
