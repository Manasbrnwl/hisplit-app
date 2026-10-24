# Closed beta on Google Play

Hisplit reads SMS, so Play reviews it more strictly than most apps. Closed
testing is the right first step: real Play installs (no "unknown app" or
Play Protect block), a small invited group, and the review happens before
anyone outside sees it.

## 0. One-time: things only you can do

1. **Play Console developer account**: https://play.google.com/console (one-time US$25, identity verification takes a few days).
   - New *personal* accounts must run a closed test with **at least 12 testers for 14 days** before they can apply for production. Organisation accounts skip this.
2. **Support email** in `lib/core/privacy_policy.dart` (`supportEmail`), then `dart run tool/privacy_html.dart`.
3. **Host the privacy policy** (`docs/privacy.html`) at a public HTTPS URL: a domain you own, Netlify/Cloudflare Pages drop, or GitHub Pages from a public repo.

## 1. Signing

- Upload key: `android/app/upload-keystore.jks`, password in `android/key.properties`. **Both are gitignored.** Store the password in a password manager and keep a copy of the .jks somewhere safe. If lost, Play support can reset the upload key, but it takes days.
- Play App Signing: on first upload, let Google manage the app signing key (default).

## 2. Google sign-in for Play builds

Play-installed builds are signed by Google's app signing key, not your debug key, so Gmail and Drive sign-in need two more **Android** OAuth clients (Google Cloud → Google Auth Platform → Clients → Create client → Android, package `in.hisplit.app`):

| Client | SHA-1 from |
|---|---|
| Upload key | `A3:81:95:9E:D8:ED:83:90:59:86:74:3F:63:74:D8:E7:5D:7E:8F:E2` |
| Play app signing key | Play Console → Test and release → App integrity → App signing → SHA-1 (after the first upload) |

Add every tester's Google account under **Audience → Test users** while the OAuth app is in Testing (limit 100).

## 3. Build

```sh
flutter build appbundle --release --build-number <N>   # N: 1, 2, 3… must increase every upload
# → build/app/outputs/bundle/release/app-release.aab
```

## 4. Play Console checklist

1. **Create app**: name *Hisplit*, app (not game), free, declarations.
2. **App content**:
   - Privacy policy: your hosted URL
   - App access: no login required (Gmail/Drive are optional)
   - Ads: no ads
   - Content rating: questionnaire (finance utility, no user-generated content shared publicly)
   - Target audience: 18+
   - Data safety: answers in [play-data-safety.md](play-data-safety.md)
   - Financial features: personal finance management, not a lender
   - **Sensitive permissions → SMS**: Permissions Declaration Form, using [play-sms-permission.md](play-sms-permission.md), with a demo video
3. **Store listing**: icon `assets/icon/play-store-512.png`, feature graphic 1024×500, at least 2 phone screenshots (`docs/screenshots/`), short and full description.
4. **Testing → Closed testing → Create track**: add testers by email list or Google Group, upload the .aab, add release notes, **Send for review**.
5. When approved, share the **opt-in link** with testers. They accept, then install Hisplit from the Play Store.

## 5. Before inviting testers

- [ ] Fresh install on a second phone: SMS import, popup over another app, budget nudge
- [ ] Gmail reminder from a tester account
- [ ] Backup on one phone, **restore on another**
- [ ] CSV opens correctly in Google Sheets and Excel (₹ and names intact)
