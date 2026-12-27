# Architecture

```
BarbellCore (Swift package, no UI)   training rules, plans, coach, storage, import
Barbell (app)                        SwiftUI screens, AppStore, rest alerts, Live Activity
BarbellWidgets (extension)           Lock Screen and Dynamic Island
```

- Swift 6, iOS 18.0 and later, iPhone only, dark only, portrait and landscape. No third-party packages.
- `AppStore` (Observable, main actor) holds the state. `DiskStore` (actor) writes it.
- Storage is an atomic JSON file with a previous copy, **not SwiftData**: the format equals the web backup, so export, import and migration share one tested path.
- Five tabs, each with its own navigation stack. The workout is a full-screen cover that shrinks to a bar above the tabs.
- Liquid Glass comes from the system bars on iOS 26 and later; older versions get the system's standard bars.
- The Xcode project is generated: `python3 scripts/project.py`.

## Moving from the Capacitor app
On first start the app reads `Documents/opengym-state.json`, converts it, saves it in its own folder and shows a notice. The old file is not changed. This only happens when both apps have the **same bundle identifier**. The app now has its own, `com.mohammedsunainali.barbell`, so people coming from the Capacitor app export a backup there and import it in Profile.
