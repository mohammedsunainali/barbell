# Release checklist

| Gate | Status | Evidence |
|---|---|---|
| A. Product complete | **PASS**, with the listed differences | `BARBELL_V1_PRODUCT_SPEC.md` |
| B. Quality | **PARTIAL** | Simulators pass; no physical iPhone |
| C. Design and accessibility | **PARTIAL** | Audits pass; no VoiceOver session by a person |
| D. Security and privacy | **PASS** for the code | The owner still has to approve the legal texts |
| E. Legal and licences | **BLOCKED** | Three questions in the licence audit |
| F. Build and distribution | **PARTIAL** | 1.0 (3) submitted for review on 27 December 2026; release is manual |

## Owner
- [x] Bundle identifier: `com.mohammedsunainali.barbell`. People coming from the Capacitor app move their data with a backup file.
- [x] Choose the Apple Developer team and signing.
- [ ] Get answers to the three licence questions.
- [ ] Approve Privacy and Terms, and publish both with a support address.
- [ ] Have a qualified trainer review the plan rules and the 26 coach notes.

## On an iPhone
- [ ] First launch in airplane mode, one full workout, lock and unlock, a phone call during rest
- [ ] Launch time, battery over an hour, haptics
- [ ] One session with VoiceOver
- [ ] The workout link with the real CalBuddy: cold start, a workout already running, locked phone, Send and Send again (`../WORKOUT_LINK.md`)

## Then
- [x] Remove the draft labels, add a link to the source
- [x] Signed archive 1.0 (3), uploaded and attached to version 1.0
- [x] Publish the source and `docs/PRIVACY.md`
- [ ] Merge and tag

## App Store Connect
- [x] Header, search results image, 8 iPhone and 5 iPhone Duo screenshots
- [x] Name, subtitle, category, promotional text, description, keywords, support address, review notes
- [x] Age rating 9+ (health and wellness topics). Free. 174 countries, not China mainland, which asks for extra filings. Manual release
- [x] Privacy policy address, and the published answer: Data Not Collected
- [ ] After the merge, change that address from `feat/native-ios` to `main` before deleting the branch
- [x] Copyright holder, App Review contact (name, phone, email)
- [x] Content rights and regulated medical device declarations
- [ ] Check the trader details shown to people in the EU
- [x] Submit for review (27 December 2026)
- [ ] Release after approval, once the licence questions and the iPhone test are done
