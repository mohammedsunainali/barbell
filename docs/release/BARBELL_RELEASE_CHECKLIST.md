# Release checklist

| Gate | Status | Evidence |
|---|---|---|
| A. Product complete | **PASS**, with the listed differences | `BARBELL_V1_PRODUCT_SPEC.md` |
| B. Quality | **PARTIAL** | Simulators pass; no physical iPhone |
| C. Design and accessibility | **PARTIAL** | Audits pass; no VoiceOver session by a person |
| D. Security and privacy | **PASS** for the code | Legal texts are drafts |
| E. Legal and licences | **BLOCKED** | Three questions in the licence audit |
| F. Build and distribution | **BLOCKED** | Unsigned archive succeeds; signing needs the owner |

## Owner
- [x] Bundle identifier: `com.mohammedsunainali.barbell`. People coming from the Capacitor app move their data with a backup file.
- [ ] Choose the Apple Developer team and signing.
- [ ] Get answers to the three licence questions.
- [ ] Approve Privacy and Terms, and publish both with a support address.
- [ ] Have a qualified trainer review the plan rules and the 26 coach notes.

## On an iPhone
- [ ] First launch in airplane mode, one full workout, lock and unlock, a phone call during rest
- [ ] Launch time, battery over an hour, haptics
- [ ] One session with VoiceOver
- [ ] The workout link with the real CalBuddy: cold start, a workout already running, locked phone, Send and Send again (`../WORKOUT_LINK.md`)

## Then
- [ ] Remove the draft labels, add a link to the source
- [ ] Merge, tag, signed archive, TestFlight, App Review
