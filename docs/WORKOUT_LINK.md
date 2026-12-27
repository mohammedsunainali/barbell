# Workout link

Another app on the same iPhone can start a workout in BARBELL and get the finished one back. The first caller is CalBuddy. The code is `ios-native/BarbellCore/Sources/BarbellCore/Link/WorkoutLink.swift` and `ios-native/Barbell/Store/AppStore+Link.swift`; change them and this page together.

Only the native app (`ios-native/`, bundle ID `com.mohammedsunainali.barbell`) has this. The web app and the Capacitor app do not.

## Start link

```
barbell-workout://start?from=calbuddy&request=6F1C2A9E-1B7D-4B0B-9C55-0A7D7B1E2F30
```

| Part | Required | Value |
|---|---|---|
| Scheme | yes | `barbell-workout`, in any case |
| Host | yes | `start`. No path (a single `/` is accepted), user, port or fragment |
| `from` | to get the workout back | `calbuddy`, in lower case. No other caller is known yet |
| `request` | no | 1 to 64 characters from `A-Z a-z 0-9 . _ -`. A UUID fits. Needs `from`. Use a new one for each workout |

Other parameters are passed over, so a newer caller can add one. A link is ignored as a whole when the host is not `start`, `from` is unknown, `request` is malformed or has no `from`, or `from` or `request` is given twice. The app still comes to the front, because iOS has already opened it, but nothing else happens and nothing is reported back.

What a valid link does:

| BARBELL's state | Result |
|---|---|
| Nothing running | Starts today's planned routines that are not done yet, or an empty workout if there are none. The workout opens |
| A workout is open or minimised | That workout opens, unchanged. It does not take over the new request, so the new request gets no answer |
| The request already led to a finished workout | No second workout. The summary of that one opens, with its Send button |
| Not set up yet | Setup comes first. The workout starts when it is over. If BARBELL is closed before that, the link is forgotten |

`from` and `request` are saved with the running workout, so they survive BARBELL being closed or killed. They stay on the finished workout too, so a return that failed can be repeated.

## Return link

```
calbuddy-workout://finished?workout=<base64url>
```

The value is UTF-8 JSON in base64url (`-` and `_` in place of `+` and `/`, no `=` at the end).

```json
{
  "v": 1,
  "id": "my2sx1m9d07bl",
  "request": "6F1C2A9E-1B7D-4B0B-9C55-0A7D7B1E2F30",
  "type": "strength",
  "start": "2026-12-25T10:00:00Z",
  "end": "2026-12-25T10:45:00Z",
  "sets": [
    { "exercise": "Barbell Bench Press", "reps": 8, "kg": 62.5 },
    { "exercise": "Plank", "seconds": 45 }
  ]
}
```

| Field | Always there | Meaning |
|---|---|---|
| `v` | yes | Format version, `1`. Refuse one you do not know |
| `id` | yes | The workout's ID. It never changes, also when the workout is corrected in BARBELL later |
| `request` | if the link had one | Unchanged from the start link |
| `type` | yes | `strength`, or `other` when every set was cardio |
| `start`, `end` | yes | ISO 8601, UTC, whole seconds. `end` can fall in the same second as `start` |
| `sets` | yes, may be empty | Finished sets in order. Warm-ups and sets that were not done are left out |
| `sets[].exercise` | yes | Name in English, or the person's own name for it |
| `sets[].reps` | no | Whole number above 0. A one-sided set gives both sides together |
| `sets[].kg` | no | Load in kilograms, up to two decimals, converted if the person uses pounds. Left out for body weight, cardio and assistance machines, where the number is help |
| `sets[].seconds` | no | For held and cardio sets, in place of `reps` |

Nothing else is sent: no workout or routine name, notes, body weight, records or history. A drop set gives its first load and reps only.

**When it is sent.** Only when the person taps "Send to CalBuddy", on the summary after finishing or later on the workout's page in History. It is never sent by itself. A workout that was not started from a link has no such button. A discarded workout sends nothing, so a caller must not wait for an answer.

**More than once.** The same workout can be sent again and gives exactly the same link. After a correction the times or sets can differ while `id` stays the same. Store by `id` and replace what is there.

**If CalBuddy does not open,** BARBELL says so. The workout stays saved and the button stays.

## What CalBuddy has to do

1. Add `barbell-workout` to `LSApplicationQueriesSchemes`, and show the button only if `canOpenURL("barbell-workout://start")` is true.
2. Register the URL scheme `calbuddy-workout` and handle `calbuddy-workout://finished`.
3. Treat the link as untrusted. Any app can open it, so check `v`, dates, numbers and sizes, and match `request` to one CalBuddy made. A person may also send a workout late, so keep requests for a while.
4. Store it with `source: .barbell` and `externalID: id` through `ActivityStore.reconcile`, which keeps each one once. `type` is already a `WorkoutKind`. `WorkoutRecord` accepts 1 to 1440 minutes, so round a very short one up to 1 and decide what to do with a workout left running for more than a day.

`WorkoutSet` in CalBuddy has no field for seconds today, so held and cardio sets would keep only their name.

`canOpenURL` only says that some app has claimed the scheme. iOS does not promise which app gets a scheme that two apps claim.

## Why a return link and not Apple Health

| | Return link | Apple Health with an external ID |
|---|---|---|
| Sets, reps and load | Yes | No standard place for them. They would have to go into custom metadata |
| Who can read it | The app that asked | Every app allowed to read workouts |
| Request ID and stable ID | Fields of our own | Custom metadata, and `HKMetadataKeyExternalUUID` or a sync identifier |
| Permission | A tap, and iOS may ask before switching apps | A Health sheet in both apps, and BARBELL is not told if reading was refused |
| Project | One entry in `Info.plist` | The HealthKit capability, which changes the entitlements and signing |
| Works without switching apps | No | Yes |
| Arrives if the person never taps Send | No | Yes |

The return link was chosen because it carries the sets, goes to one app only and needs no change to signing. Its price is that the person has to tap Send. Apple Health can be added later for people who want workouts there; then the two copies must be matched by `id`.

The place to return to is a fixed list in the code. A link cannot name its own address, because then any web page could offer a link that sends somebody's training to it.

## Checks

See `LinkTests.swift` in `BarbellCoreTests` and `BarbellUITests`, and "Started from another app" in `AppStoreTests.swift`.

On 27 December 2026 the round trip with the real CalBuddy passed three times in a row on the iOS 27.2 simulator. Before that it froze twice on finishing a workout: cancelling the rest alert waited for iOS on the main thread. `RestAlerts` now does that off the main thread. It has not been tried between two iPhone apps yet.

