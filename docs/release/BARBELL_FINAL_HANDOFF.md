# Handoff

BARBELL is now a native SwiftUI iPhone app. Version 1.0 (3) was **submitted for App Review on 27 December 2026**. After approval it waits for a manual release. The legal questions and real-device testing remain open.

- **Code:** `ios-native/` on branch `feat/native-ios`. It is public and in review as a pull request; nothing is merged.
- **Web app:** kept and passing all its tests.
- **Open it:** `ios-native/Barbell.xcodeproj` in Xcode 27, choose an iPhone simulator, Run.
- **On your iPhone:** choose your team under Signing & Capabilities for both Barbell and BarbellWidgets.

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
2. Finish the open items in App Store Connect.
3. Take the three licence questions to a lawyer.

Details: `BARBELL_RELEASE_CHECKLIST.md`.
