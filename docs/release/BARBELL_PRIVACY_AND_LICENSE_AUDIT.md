# Privacy and licences

## Privacy
- Nothing is collected or sent. The privacy manifest declares no tracking, no collected data and no required-reason APIs, which matches the code.
- One workout can be passed to another app on the same iPhone, when that app asked for it and the person taps Send. What is in it: `../WORKOUT_LINK.md`.
- App Store privacy answer: **Data Not Collected**.
- The only permission requested is notifications.
- Export compliance: no non-exempt encryption.
- The Privacy and Terms screens describe what the code does. They name no company or date; questions go to the project's public issues page. `docs/PRIVACY.md` carries the same privacy text.

## Licences
| Item | Status |
|---|---|
| openGym, AGPL v3 | App stores are allowed by an extra permission in `NOTICE.md`, if the source stays available |
| MIT and OFL texts | Shown in full under Profile → Licences |
| Exercise photos | Not shipped; ownership disputed |

## Questions for a lawyer
1. The app store permission is given by "the copyright holder" for "the openGym mobile application". Does it cover this rewritten app, sold under another name, and the work of openGym's 40 or so other contributors?
2. The exercise text reached the project under MIT from a dataset that copied it from ExerciseDB. Could that dataset grant the licence?
3. The published source must match the released app. The app links to the public repository, where the source is on `feat/native-ios` until it is merged.
