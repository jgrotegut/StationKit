# StationKit

Shared code for the Research Station apps (Heuristic Eval, Usability Lab, Findings Hub) by Gutos LLC.

- **StationKit** (Foundation only): the findings file `<name>.findings.md` (read and write), the suite's apps, severity scale and colours as hex, and a ZIP writer.
- **StationUI** (SwiftUI): light/dark colours, the severity palette and badges, Dynamic Type helpers, and the primary button style.

The findings file is the suite's open format: Markdown with YAML front matter, so any app or AI model can read it. See `Sources/StationKit/FindingsDocument.swift` for the format.

Apps depend on a tagged version:

```swift
.package(url: "https://github.com/jgrotegut/StationKit", from: "0.1.0")
```

Test with `swift test`.

## Launch animation (0.2.0)

`SuiteSplashView(app:onFinished:)` in StationUI is the launch animation for every app: the icon's pieces come together and the app's colour appears where they overlap, each app with its own motion (Heuristic Eval: diagonal meet; Usability Lab: phone rises, circle drops with a bounce; Findings Hub: three cards arrive one after another). About 1.3 s, never blocks touches, Reduce Motion fades in. Put it in a ZStack above the root view and remove it in `onFinished` with a 0.35 s fade. `SuiteMark(app:size:)` draws the finished mark.

## Files in iCloud or on the device (StationFiles)

`SuiteLibrary` is each app's list of items, in the app's iCloud Drive folder or in `Documents/<Plural item name>` on the device ("Store in iCloud", on by default when signed in). See SUITE.md, "iCloud sync".

```swift
let library = SuiteLibrary(
    config: LibraryConfig(folderName: "Evaluations", fileExtension: "heval",
                          containerIdentifier: "iCloud.org.gutos.research.heuristiceval"),
    merge: { current, others in try StudyMerge.merge(current, others) })
await library.start()                       // finds iCloud, watches the folder
library.items                               // newest first, with download state
let url = library.newItemURL(named: "Checkout review")
try await SuiteLibrary.write(data, to: url) // coordinated
let data = try await SuiteLibrary.read(url) // downloads first if needed
try await library.setStoreInICloud(false)   // moves every item; ask first
let watcher = ItemWatcher(url: url) { _ in /* reload if the data changed */ }
```

Each app needs the iCloud Documents capability with its container, and an `NSUbiquitousContainers` entry in Info.plist (`NSUbiquitousContainerIsDocumentScopePublic` true, `NSUbiquitousContainerName` the app name) so the folder shows in iCloud Drive. Apple platforms only; the tests cover the on-device folder (iCloud needs a signed-in device).

## Numbers on findings (0.4.0)

`FindingsDocument.Finding.metric` holds one number behind a finding (flat `metric_*` fields in the file): `Metric(value: 42, unit: "%", label: "drop-off at payment", n: 12400, nLabel: "sessions").summary` is "42% drop-off at payment · 12,400 sessions". `SuiteMethod` lists the method ids, including survey, analytics, ab-test, interviews, support and other for research from other tools (`app: import`). Files stay `rs: 1`; older readers skip the new fields.
