# Build report

| Item | Value |
|---|---|
| Release archive | **Succeeds, signed and unsigned** |
| App size | 11 MB before App Store compression |
| Architectures | `arm64`, `arm64e` |
| Version | 1.0 (3) |
| Minimum system | iOS 18.0 |
| Bundle identifier | `com.mohammedsunainali.barbell`, chosen by the owner; the widget adds `.widgets` |
| TestFlight | 1.0 (1) on 25 December 2026, 1.0 (2) and 1.0 (3) on 27 December 2026, all processed. No testers invited |
| Apple's one warning | On Apple silicon Macs the `arm64e` build needs macOS 26.5. Mac and Vision Pro availability are turned off, since neither was tested |

## Fixed
The archive failed at first: Enhanced Security builds the app for `arm64e`, but local packages do not follow. The project now sets `iOSPackagesShouldBuildARM64e`, and the protection stays on.

## Coach
Safety rules read every message first. Rules then work out the request. Only when they are unsure does Apple's on-device model (iOS 26 and later, where available) choose the topic. Answers come from the person's log, their plan or 26 fixed notes.

**The model never writes advice.** Free-text answers were tried and stated wrong training facts, so they were rejected. That is also why answers are not streamed word by word.

## Launch time
About 2.0 s on a simulator. The app's own code takes about 0.16 s; loading Apple's Charts framework accounts for most of the rest. It must be measured on a phone.

## Rebuild
```sh
cd ios-native
python3 scripts/project.py
xcodebuild archive -project Barbell.xcodeproj -scheme Barbell -destination "generic/platform=iOS" -archivePath build/Barbell.xcarchive CODE_SIGNING_ALLOWED=NO
```
