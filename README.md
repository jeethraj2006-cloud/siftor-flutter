# Siftor Flutter

A fast, privacy-first, swipe-based email triage app built with Flutter (Android-first, cross-platform).

Ported directly from the [Siftor](https://github.com/jeethraj2006-cloud/Siftor) web app with the exact **Warm Paper Light** (`#F3F0E8`) / **Espresso Dark** (`#1C1A17`) editorial palette, `#E05A2B` burnt-orange accent, 1px hairline borders, and **Instrument Serif / Inter / IBM Plex Mono** typography.

## Features
- **On-Device 3-Tier Human-First Priority Sorting** (`lib/logic/email_priority_scorer.dart`):
  - **Tier 1 (Priority):** People you emailed before. Also login codes, flights, and receipts from senders that pass DMARC, even from `noreply@` / `notifications@`.
  - **Tier 2 (General):** Unknown senders. Alerts with pressure words such as "urgent" or "password reset" also stay here. Bulk mail with an alert word also stays here.
  - **Tier 3 (Low Priority):** Newsletters, bulk mail, promo senders, and unsubscribe-header emails. All mail from muted senders also goes here.
- **Physics-Based Swipe Card Deck** with spring-back, subtle rotation, `HapticFeedback`, tilted stamps, and axis-separated vertical scrolling inside each card:
  - **Swipe Right:** Green `DONE` stamp (Mark as Read. The email stays in the Gmail inbox, but Siftor does not show it again.)
  - **Swipe Left:** Amber `LATER` stamp (Save for Later. In Gmail mode, the list lasts until you close the app.)
  - **Swipe Down (header):** Red `UNSUB` stamp (Archive and Mute Sender. New mail from the sender goes to Low Priority. You can unmute a sender in Settings. On a short screen or with large text, this drag scrolls the card instead. The Unsub button still works.)
  - **Star** and **Trash** buttons on each card and list row
  - **Undo** button & toast Undo to restore the last swiped card/batch
- **Zero-Server Privacy Onboarding Card** (shown on first launch and accessible from Settings shield icon).
- **STACK | LIST View Toggle** with instant search, `Select All` / `Clear All`, and bulk actions (`Done`, `Later`, `Trash`, `Unsub`).
- **Saved for Later View**, **Reply Bottom Sheet** (local deterministic polisher `polishNoteIntoEmail`, with a simulated voice recorder in Demo Mode only), and **Inbox Zero!** celebration screen with session stats.
- **Demo Mode** works immediately with 12 realistic mock emails (zero login required).
- **Live Gmail Mode** with `google_sign_in` + `googleapis` (`https://www.googleapis.com/auth/gmail.modify`). Siftor loads only the unread mail in your inbox. Tokens stay strictly in memory only. Siftor does not write email text to disk. When you open an attachment, Siftor puts a copy in the app cache. Siftor deletes these copies when you disconnect or start the app again.

## Android Configuration
- **Application ID / Package name:** `com.jeeth.siftor`
- **OAuth 2.0 Android Client ID:** `1009909565046-t704cg538garl2v44vuobgji34vdqgqp.apps.googleusercontent.com`
- **Debug / Current Release Keystore SHA-1:** `B9:C4:0A:D3:6B:56:08:DB:1D:83:69:47:F2:1F:31:CE:18:9F:E8:81`

> Note: Google Play Services matches the Android OAuth Client ID automatically using the app's package name (`com.jeeth.siftor`) and signing certificate SHA-1. If you later configure a dedicated Play Store release keystore, add that keystore's SHA-1 in Google Cloud Console too.

## Development & Build
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The compiled release APK is output to:
`build/app/outputs/flutter-apk/app-release.apk`
