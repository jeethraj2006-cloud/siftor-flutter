import 'package:material_ui/material_ui.dart';

import '../models/email_models.dart';
import 'demo_banner_uri.dart';

int _ts(String iso) => DateTime.parse(iso).millisecondsSinceEpoch;

/// 12 realistic mock emails intentionally placed in mixed order
/// so the 3-tier EmailPriorityScorer demonstrably sorts:
/// Tier 1 (Humans + OTPs/Flights/Bank Alerts) -> Tier 2 (General) -> Tier 3 (Newsletters/Promos).
final List<EmailItem> kDemoMockEmails = [
  EmailItem(
    id: 'em-promo-clothing',
    senderName: 'Northloom Goods',
    senderEmail: 'newsletter@northloom.shop',
    avatarInitials: 'NG',
    avatarColor: const Color(0xFF6B6860),
    timestamp: '9:12 AM',
    receivedAt: _ts('2026-12-20T09:12:00-08:00'),
    subject: 'Final hours: 30% off autumn wool overshirts',
    body:
        'Our seasonal sale closes tonight at midnight.\n\n'
        'Take 30% off heavyweight merino layers, waxed field jackets, and relaxed twill trousers before stock resets for winter.\n\n'
        'Use promo code AUTUMN30 at checkout. Free shipping applies on orders over \$95.\n\n'
        'You received this email because you subscribed to product launches from Northloom Goods. Unsubscribe anytime below.',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: true,
    hasBulkHeader: true,
    suggestedVoiceNote: 'not interested, unsubscribe me from these sales',
  ),
  EmailItem(
    id: 'em-friend-dinner',
    senderName: 'Maya Patel',
    senderEmail: 'maya.patel@fastmail.com',
    avatarInitials: 'MP',
    avatarColor: const Color(0xFF2E6F4E),
    timestamp: '10:42 AM',
    receivedAt: _ts('2026-12-20T10:42:00-08:00'),
    subject: 'Dinner Thursday near the park?',
    body:
        'Hey!\n\n'
        "It feels like ages since we caught up properly. Are you free this Thursday around 7:00 PM? That little ramen place on Alder Street finally opened their heated patio, and they don't do huge queues midweek.\n\n"
        'Let me know if Tuesday or Friday works better instead—I can grab a table for us either way.\n\n'
        'Maya',
    isKnownContact: true,
    hasRepliedBefore: true,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote:
        "tell her I'm free Thursday at 7 and would love to try the ramen spot",
  ),
  EmailItem(
    id: 'em-login-code',
    senderName: 'Signal Vault',
    senderEmail: 'no-reply@auth.signalvault.io',
    avatarInitials: 'SV',
    avatarColor: const Color(0xFF9E3424),
    timestamp: '10:58 AM',
    receivedAt: _ts('2026-12-20T10:58:00-08:00'),
    subject: 'Your one-time login code: 482 917',
    body:
        'Use the verification code (OTP) below to finish signing in on your Android device:\n\n'
        '482 917\n\n'
        "This code expires in 10 minutes. If you didn't request this sign-in, you can safely ignore this message or lock your active sessions from account security settings.",
    bodyHtml: '''
<table role="presentation" border="0" cellspacing="0" cellpadding="0" width="100%" style="padding-bottom:16px;max-width:516px;min-width:220px">
  <tbody>
    <tr>
      <td width="8" style="width:8px"></td>
      <td>
        <table role="presentation" border="0" cellspacing="0" cellpadding="0" width="100%" style="border:1px solid #DADCE0;border-radius:8px;background-color:#FFFFFF">
          <tbody>
            <tr>
              <td style="padding:28px 36px 16px 36px;text-align:center">
                <div style="font-size:11px;font-weight:600;letter-spacing:1.2px;color:#9E3424;margin-bottom:8px">SECURITY ALERT</div>
                <h2 style="margin:0;font-size:20px;line-height:1.3;color:#181715">New sign-in on Android</h2>
              </td>
            </tr>
            <tr>
              <td style="padding:8px 32px 24px 32px;font-size:14px;line-height:1.6;color:#35322C">
                <p style="margin:0 0 12px 0">We noticed a new sign-in to your Signal Vault account on an Android device. Enter the one-time verification code (OTP) below to finish:</p>
                <div style="text-align:center;margin:16px 0;padding:14px 24px;border-radius:8px;background-color:#F3F0E8;border:1px solid #DCD7CB;font-size:26px;font-weight:700;letter-spacing:5px;color:#181715">482 917</div>
                <p style="margin:0 0 16px 0">This code expires in 10 minutes. If you didn&#39;t request this sign-in, review your active sessions right away.</p>
                <table role="presentation" border="0" cellspacing="0" cellpadding="0" width="100%">
                  <tbody>
                    <tr>
                      <td align="center" style="padding:8px 28px">
                        <a href="https://signalvault.example/security/activity" style="color:#C84C21;font-weight:600;text-decoration:underline">Check security activity</a>
                      </td>
                    </tr>
                  </tbody>
                </table>
              </td>
            </tr>
          </tbody>
        </table>
      </td>
      <td width="8" style="width:8px">&nbsp;</td>
    </tr>
  </tbody>
</table>
''',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote: 'thanks, got the code',
  ),
  EmailItem(
    id: 'em-newsletter-tech',
    senderName: 'Weekend Compiler',
    senderEmail: 'digest@weekendcompiler.news',
    avatarInitials: 'WC',
    avatarColor: const Color(0xFF4A5866),
    timestamp: '7:30 AM',
    receivedAt: _ts('2026-12-20T07:30:00-08:00'),
    subject: 'Issue #184: Local-first apps, tiny SQLite tricks & calm software',
    body:
        'Good morning,\n\n'
        "In this week's issue:\n\n"
        '• Why more indie mobile apps are ditching central cloud sync for direct device-to-device storage.\n'
        '• A practical breakdown of spring physics curves that actually feel natural under a thumb.\n'
        '• Three open-source fonts designed specifically for compact dark-mode screens.\n\n'
        'Happy reading,\n'
        'The Weekend Compiler Team\n\n'
        'Manage preferences or unsubscribe in one click.',
    bodyHtml: '''
<p style="margin:0 0 14px 0"><img src="$kWeekendCompilerBannerUri" alt="Weekend Compiler Issue #184" width="600" style="max-width:100%;height:auto;border-radius:6px"></p>
<h2 style="margin:0 0 8px 0;font-size:19px;line-height:1.25;color:#181715">Local-first apps &amp; calm software</h2>
<p style="margin:0 0 12px 0;font-size:14px;line-height:1.6;color:#35322C">Good morning! Here are three reads worth saving for a quiet coffee this weekend:</p>
<h3 style="margin:14px 0 6px 0;font-size:14px;color:#181715">In this week&#39;s issue</h3>
<ul style="margin:0 0 14px 0;padding-left:20px;font-size:14px;line-height:1.6;color:#35322C">
  <li><strong>Device-first storage:</strong> Why more indie apps are ditching central cloud sync. <a href="https://weekendcompiler.news/issue-184/local-first">Read essay</a></li>
  <li><strong>Thumb-friendly motion:</strong> A practical guide to spring physics curves that feel natural. <a href="https://weekendcompiler.news/issue-184/springs">Explore demos</a></li>
  <li><strong>Compact typefaces:</strong> Three open-source fonts tuned for dark-mode phone screens. <a href="https://weekendcompiler.news/issue-184/fonts">Browse fonts</a></li>
</ul>
<p style="margin:0 0 12px 0;font-size:14px;line-height:1.55;color:#35322C">Happy reading,<br><strong>The Weekend Compiler Team</strong></p>
<p style="margin:12px 0 0 0;font-size:12px;color:#6B6860"><a href="https://weekendcompiler.news/preferences">Manage preferences</a> · <a href="https://weekendcompiler.news/unsubscribe">Unsubscribe</a></p>
''',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: true,
    hasBulkHeader: true,
    suggestedVoiceNote: 'save this for reading on the weekend',
  ),
  EmailItem(
    id: 'em-manager-project',
    senderName: 'David Chen',
    senderEmail: 'd.chen@harborline.co',
    avatarInitials: 'DC',
    avatarColor: const Color(0xFF3F5E7A),
    timestamp: '10:15 AM',
    receivedAt: _ts('2026-12-20T10:15:00-08:00'),
    subject: 'Quick check on Q1 onboarding checklist before 4pm',
    body:
        'Hi Alex,\n\n'
        'Hope your morning is going smoothly. Product is asking for a quick sanity check on the updated onboarding copy before we lock the release branch at 4:00 PM today.\n\n'
        "Have you had a chance to review the two privacy-card edits? No need for a big doc—a short reply confirming whether we're good to ship is plenty.\n\n"
        'Thanks,\n'
        'David',
    isKnownContact: true,
    hasRepliedBefore: true,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote:
        'tell him I reviewed both edits and we are good to ship before 4pm',
  ),
  EmailItem(
    id: 'em-flight-confirm',
    senderName: 'Cascade Air',
    senderEmail: 'notifications@cascadeair.com',
    avatarInitials: 'CA',
    avatarColor: const Color(0xFF3B566E),
    timestamp: '8:50 AM',
    receivedAt: _ts('2026-12-20T08:50:00-08:00'),
    subject: 'Flight confirmation & boarding pass: SEA to SFO (CA 418)',
    body:
        'Your itinerary is confirmed and mobile check-in is now open.\n\n'
        'Confirmation: K7R4QM\n'
        'Flight: CA 418 · Departs Saturday, 8:25 AM (Gate B12)\n'
        'Seat: 14A (Window)\n'
        'Carry-on: 1 personal item + 1 overhead bag included\n\n'
        'Please arrive at the terminal at least 75 minutes prior to departure.',
    attachments: const [
      EmailAttachment(
        filename: 'BoardingPass_CA418.pdf',
        mimeType: 'application/pdf',
        size: 151552,
        attachmentId: 'demo-boarding-pass',
      ),
    ],
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote: 'thanks, noted my gate and confirmation code',
  ),
  EmailItem(
    id: 'em-bank-alert',
    senderName: 'Meridian Bank Alerts',
    senderEmail: 'alerts@meridianbank.com',
    avatarInitials: 'MB',
    avatarColor: const Color(0xFFA46D1B),
    timestamp: '9:34 AM',
    receivedAt: _ts('2026-12-20T09:34:00-08:00'),
    subject: 'Bank alert: Large card purchase of \$412.80',
    body:
        'We noticed a purchase on your debit card ending in 3829:\n\n'
        'Merchant: Cedar Optical Studio\n'
        'Amount: \$412.80\n'
        'Location: Portland, OR\n\n'
        'If you recognize this charge, no action is needed. If not, open your Meridian Bank app immediately to freeze your card.',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote: 'yes I recognize this purchase from Cedar Optical',
  ),
  EmailItem(
    id: 'em-dentist-reminder',
    senderName: 'Dr. Hannah Brooks',
    senderEmail: 'frontdesk@brooksdentalcare.com',
    avatarInitials: 'HB',
    avatarColor: const Color(0xFF3D6B5E),
    timestamp: 'Yesterday',
    receivedAt: _ts('2026-12-19T16:20:00-08:00'),
    subject: 'Appointment reminder: Routine cleaning Tuesday at 3:00 PM',
    body:
        'Hello Alex,\n\n'
        'This is a friendly reminder of your upcoming dental cleaning with Dr. Hannah Brooks:\n\n'
        'Date: Tuesday, Dec 22\n'
        'Time: 3:00 PM (please arrive 10 minutes early)\n'
        'Location: 214 Maple Ave, Suite 3B\n\n'
        'Reply directly to this email if you need to reschedule or confirm your slot. We look forward to seeing you!\n\n'
        'Warmly,\n'
        'Brooks Dental Care',
    isKnownContact: true,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    isTimeSensitive: true,
    suggestedVoiceNote:
        "tell her I'll be there Tuesday at 3pm and confirm my slot",
  ),
  EmailItem(
    id: 'em-sibling-photos',
    senderName: 'Elena Rivera',
    senderEmail: 'elena.rivera@icloud.com',
    avatarInitials: 'ER',
    avatarColor: const Color(0xFF8C5A3C),
    timestamp: 'Yesterday',
    receivedAt: _ts('2026-12-19T14:05:00-08:00'),
    subject: 'Mom’s birthday brunch menu ideas',
    body:
        "Hey! I started thinking about food for Mom's birthday brunch next Sunday.\n\n"
        'I can handle the smoked salmon bagels and fruit platter if you want to pick up the cold brew growler from Roastery Nine and maybe those cardamom buns she likes?\n\n'
        'Also send me the candid photo of her and Dad from the coast trip when you have a second—I want to print it in a small frame!',
    isKnownContact: true,
    hasRepliedBefore: true,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote:
        "tell her I'll grab the cold brew and cardamom buns and send the photo tonight",
  ),
  EmailItem(
    id: 'em-bookclub',
    senderName: 'Samir Haddad',
    senderEmail: 'samir@haddad.me',
    avatarInitials: 'SH',
    avatarColor: const Color(0xFF5A6B5D),
    timestamp: 'Yesterday',
    receivedAt: _ts('2026-12-19T11:30:00-08:00'),
    subject: 'Re: January book club pick?',
    body:
        'Just throwing two options in the ring before everyone votes:\n\n'
        '1. The Overstory — longer, totally worth it for the pacing.\n'
        '2. Small Things Like These — super crisp weekend read so nobody falls behind.\n\n'
        "Let me know which one gets your vote and I'll lock in the date for our living room meetup.",
    isKnownContact: true,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote:
        'tell him I vote for Small Things Like These so everyone finishes it',
  ),
  EmailItem(
    id: 'em-utility-bill',
    senderName: 'Evergreen Power',
    senderEmail: 'statements@evergreenpower.example',
    avatarInitials: 'EP',
    avatarColor: const Color(0xFF524F48),
    timestamp: '2 days ago',
    receivedAt: _ts('2026-12-18T08:15:00-08:00'),
    subject: 'Your December electricity statement is ready',
    body:
        'Your monthly statement is now available to view.\n\n'
        'Amount due: \$84.16\n'
        'Auto-pay date: January 4\n'
        'Usage vs. last month: 9% lower\n\n'
        'No action is required if your linked checking account remains active. This is a regular account statement update.',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: false,
    suggestedVoiceNote: 'looks good, auto-pay is set',
  ),
  EmailItem(
    id: 'em-cloud-promo',
    senderName: 'CloudBox Storage',
    senderEmail: 'promotions@cloudbox.example',
    avatarInitials: 'CB',
    avatarColor: const Color(0xFF6B6860),
    timestamp: '3 days ago',
    receivedAt: _ts('2026-12-17T15:00:00-08:00'),
    subject: 'Limited-time deal: 2 TB Pro with 2 months free',
    body:
        'Running low on backup space?\n\n'
        'Switch to CloudBox Pro before December 31 to unlock 2 TB of encrypted photo backup, smart folder sharing, and extended version history—with two full months free on annual billing.\n\n'
        'You can opt out of promotional emails anytime using the unsubscribe link below.',
    isKnownContact: false,
    hasRepliedBefore: false,
    hasUnsubscribeHeader: true,
    hasBulkHeader: true,
    suggestedVoiceNote: 'no thanks, unsubscribe from promos',
  ),
];
