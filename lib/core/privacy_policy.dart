/// The privacy policy, shown in the app and published from docs/privacy.html.
/// Keep the two in step: every statement here must stay true of the code.
const privacyUpdated = '24 October 2026';

/// TODO(owner): replace with the support address published on Play.
const supportEmail = 'SUPPORT_EMAIL';

const privacySections = <(String, String)>[
  (
    'The short version',
    'Hisplit keeps your money data on your phone. There are no Hisplit servers, no analytics, no ads, and nothing is sold. '
        'Data leaves your phone only when you ask: a reminder you send from your Gmail, a backup to your own Google Drive, or a file you share.'
  ),
  (
    'SMS',
    'With your permission, Hisplit reads transaction alerts from banks, card issuers and payment apps (senders with letter IDs such as VM-HDFCBK). '
        'Messages from phone numbers, which are personal conversations, are skipped before they reach the app. One-time passwords, offers and payment requests are discarded. '
        'Hisplit cannot send SMS and cannot move money.'
  ),
  (
    'What is stored on your phone',
    'Your transactions and the original alert each came from, the people, groups and splits you add, your budget and alert settings. '
        'It is kept in the app\'s private storage, which other apps cannot read.'
  ),
  (
    'Gmail reminders',
    'If you choose to send a payment reminder, Hisplit asks Google for permission to send email on your behalf (the gmail.send scope only). '
        'It cannot read, list or delete your mail. Each reminder is shown to you before it is sent, goes from your own account, and is sent directly from your phone to Google.'
  ),
  (
    'Google Drive backup',
    'If you turn on backup, Hisplit saves a copy of its database to a private app folder in your Google Drive (the drive.appdata scope). '
        'It cannot see any other files in your Drive. The backup includes your ledger and the original alert text. It travels over HTTPS straight from your phone to Google and is stored by Google under your account. '
        'You can delete it from Settings → Backup in the app, or in Google Drive under Settings → Manage apps → Hisplit → Delete hidden app data.'
  ),
  (
    'Google API data',
    'Hisplit\'s use and transfer of information received from Google APIs adheres to the Google API Services User Data Policy, including the Limited Use requirements. '
        'Google account data is used only to send the reminders you write and to store and restore your backup. It is never used for advertising, never sold, and never read by people.'
  ),
  (
    'Sharing',
    'Hisplit shares nothing on its own. When you export a CSV or share a reminder through another app, the file or text goes where you choose.'
  ),
  (
    'Permissions',
    'Receive and read SMS: to build your ledger from bank alerts. Display over other apps: to show the "you just paid" popup with a split option. '
        'Notifications: budget nudges. Run at startup: to keep the evening budget note scheduled after a restart. Internet: only for Gmail reminders and Drive backup.'
  ),
  (
    'Deleting your data',
    'Uninstalling Hisplit, or clearing its storage in Android settings, deletes everything on the phone. Delete the Drive backup as described above, '
        'and remove Hisplit\'s Google access at any time at myaccount.google.com/permissions.'
  ),
  (
    'Children',
    'Hisplit is not directed at children under 13.'
  ),
  (
    'Changes and contact',
    'If this policy changes, the new version will be in the app and on this page with a new date. Questions: $supportEmail.'
  ),
];
