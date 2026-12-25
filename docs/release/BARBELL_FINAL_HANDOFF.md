# Handoff

BARBELL is now a native SwiftUI iPhone app. It is complete enough to test on a phone, and **not ready to submit**: signing, legal questions and real-device testing remain.

- **Code:** `ios-native/` on branch `feat/native-ios`. Nothing is pushed, merged or uploaded.
- **Web app:** kept and passing all its tests.
- **Open it:** `ios-native/Barbell.xcodeproj` in Xcode 27, choose an iPhone simulator, Run.
- **On your iPhone:** choose your team under Signing & Capabilities for both Barbell and BarbellWidgets. Xcode may ask for another bundle identifier.

## Differences from the brief
| Brief | Built | Why |
|---|---|---|
| Learn from Focus as a SwiftUI app | Method only | Focus is a Flutter app |
| SwiftData | JSON files | Same format as backups and the old app |
| Streaming, model-written coach answers | Fixed, sourced answers | The model stated wrong training facts |
| Exercise pictures | Diagram and written steps | No licence |
| Apple Health | Not included | Optional in the brief |

## Next
1. Run it on your iPhone.
2. Decide the bundle identifier and team.
3. Take the three licence questions to a lawyer.

Details: `BARBELL_RELEASE_CHECKLIST.md`.
