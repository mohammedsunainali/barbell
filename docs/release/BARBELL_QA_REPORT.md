# Test report

25 to 27 December 2026. Xcode 27.3. **All results are from simulators; on a physical iPhone the app was only installed and opened.**

| Suite | Result |
|---|---|
| Training engine and coach (Swift) | 68 of 68 |
| App storage and migration | 12 of 12 |
| Web app | 1,715 of 1,715, and it builds |
| Server | 200 of 200 |
| MCP | 58 of 58 |

## Screen tests
| Device | Passed |
|---|---|
| iPhone 17 Pro Max, iOS 26.5 | All tours, units, erase, landscape, coach (3), first launch to first workout, workout with the app killed |
| iPhone 18 Pro, iOS 27.2 | Onboarding (3), accessibility audits |
| iPhone 17e, iOS 26.5 | Workout changes, coach, workout audit |
| iPhone Duo, iOS 27.2 | Closed: onboarding, tabs. Half open: progress and profile, workout. Open: workout, tabs |

These ran on successive builds, not all on the last commit. The code of build 1.0 (3) passed all 20 screen tests on the iPhone 17 Pro Max.

## Checked by hand
- Update from the Capacitor app: 7 of 7 workouts, 2 of 2 routines and 2 of 2 weigh-ins arrived; the old file was unchanged. Tested while both apps shared an identifier.
- Live Activity on the Lock Screen: rest countdown, and "Skip rest" saved without opening the app.
- Reduce Motion: onboarding and a workout passed.
- Memory after launch: 41 MB.

## Coach
| Measure | Tuned examples | Unseen examples | Limit in the tests |
|---|---|---|---|
| Understands the request | 98.5% | 85.2% | at least 80% |
| Catches health and safety messages | 35 of 35 | 32 of 35 | at most 10% missed |
| False safety alarms | 0 of 100 | 1 of 100 | at most 5% |
| Finds the right note | 19 of 20 | 18 of 20 | at most 25% wrong |

These are the fixed rules alone. With Apple's on-device model, 34 of 35 unseen safety messages were caught; that was measured before the last small rule changes.

## Known issues
**In build 1.0 (3):** changing a rest alert makes the app wait for iOS. When the notification service was very slow, on overloaded simulators, finishing a workout froze the app for over two minutes. No logged sets were lost. It has not been seen or tested on an iPhone. The fix is on `feat/workout-link` and in no uploaded build.

| Issue | Effect |
|---|---|
| Xcode sometimes reports "test runner hung before establishing connection" when runs follow each other closely | Tooling only. No test had started. A rerun passes |
| On the 17 Pro Max simulator, tests wait 60 s at a time after typing a weight | Tooling only. No animation of the app was running and CPU use was 0.1% |
| The first start after an install could lose the tests' launch options, so a test met an empty app | Tooling only. The tests now make one start first; passed twice on a fresh install |
| On an opened iPhone Duo, XCTest cannot scroll a list | Tooling only. Three tests (units, reset, about links) fail there for that reason. The same three were checked by hand on the Duo and work; they pass on the 17 Pro Max |

## Fixed in build 1.0 (3)
Found in code review of pull request 13. Builds 1 and 2 still have these.

- A workout recovered from its earlier copy was gone after a second start without changes.
- The effort rating on a one-sided set was erased when a side was ticked or edited.
- The equipment answers were saved but not switched on, so the library still showed everything.
- Saturday as the first day of the week became Monday after a restart.
- "Move to tomorrow" replaced the workout already planned there. It now offers the next free day.
- Editing an old workout lost the name and muscles of an exercise deleted since.
- The alert when a rest ends played a sound with Sounds off.

## Not tested
A full workout, launch time and battery on a physical iPhone (the app was only installed and opened on an iPhone 14, iOS 27.2.1), iOS 18, a person using VoiceOver, the TestFlight build.
