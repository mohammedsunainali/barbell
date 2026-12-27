# Repository audit

Date: 25 December 2026. Starting commit `f5219739`. Branch `feat/native-ios`, not pushed on that day; public since 27 December 2026 as pull request 13.

| Part | What it is | Role for the iPhone app |
|---|---|---|
| `ios-native/` | Native SwiftUI app, new on this branch | The iPhone product |
| `frontend/` | React 19 web app | Web product and functional reference; still works |
| `frontend/ios`, `frontend/android` | Capacitor shells | Kept. The native app reads the data the iOS shell saved |
| `api/`, `mcp/`, `web/` | Server, LLM bridge, nginx | Not used by the iPhone app |

## Focus as a reference
The brief describes Focus as a native Swift app. It is a **Flutter** app: only its tab bar, Live Activity and Screen Time extensions are Swift. It was read, never changed. What carried over is method (one token file, native tab bar, motion rules), not code, branding or data.

## Reused logic
The training rules were ported to Swift and compared with the web engine through generated reference data (`ios-native/scripts/golden.mjs`): progression, records, plans, units, CSV import and backups.
