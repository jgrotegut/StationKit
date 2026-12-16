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
