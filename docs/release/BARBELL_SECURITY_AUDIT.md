# Security audit, iPhone app

| Check | Result |
|---|---|
| Network code | None. No `URLSession`, web view or address in the app code |
| Keys, tokens, certificates on the branch | None found (pattern scan of the whole diff) |
| Third-party packages | None |
| Enhanced Security, pointer authentication | On for the app and its package (`arm64`, `arm64e`) |
| Sandboxed build scripts | On |
| Imported files | Size limit, validated before anything is replaced, previous data kept |
| Links from other apps | `barbell-workout://start` can only open a running workout or start one. Every part is checked, and a link cannot say where a workout is sent; see `../WORKOUT_LINK.md` |
| Coach | Cannot change data itself. Each change is a proposal, checked, then applied by the person |
| Test launch options | Compiled only into debug builds (`#if DEBUG`) |

## Good to know
- Training data is protected by the iPhone's standard file protection, not by separate encryption.
- An exported backup is readable text.

The server and web app were changed earlier on this branch (patched dependencies, guard against a damaged database). They are not part of the iPhone app.
