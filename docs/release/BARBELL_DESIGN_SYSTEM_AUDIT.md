# Design system in SwiftUI

Tokens: `ios-native/Shared/` (colours) and `Barbell/Design/Theme.swift` (type, space, motion).

| Token | Value |
|---|---|
| Yellow | `#FFED00`, light `#FFF44A`, deep `#D8C800` |
| Background, card, raised, border | `#000000`, `#111111`, `#1B1B1B`, `#2B2B2B` |
| Text | `#FFFFFF`, `#D0D0D0`, muted `#8E8E8E` |
| Success, error, info | `#54B66B`, `#E45B5B`, `#5D8FDB` |
| Type | Poppins 400–700, scales with the system text size |

**One change:** muted text went from `#888888` to `#8E8E8E` for contrast.

| Pair | Contrast (4.5 needed) |
|---|---|
| Muted on black / card / raised | 6.41 / 5.76 / 5.26 |
| Error on card | 5.35 |
| Info on card | 5.77 |
| Success on card | 7.45 |
| Black on yellow | 16.85 |

## Accessibility
- Apple's audit runs on 13 screen states. It fails the test when a labelled button is too small. All pass.
- The same audit also reports contrast and text-size warnings. The colour pairs above were calculated and pass; the set numbers and exercise circles keep a fixed size, and so do the step numbers in an exercise. Text passing under the translucent bars is also reported.
- Checked at accessibility-extra-large text: onboarding, workout and the tabs. Coach, Progress and Profile were not checked by eye at that size.
- **Not done:** a full session with VoiceOver by a person.
