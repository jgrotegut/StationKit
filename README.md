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

## Personal details (0.8.0)

What goes to AI has likely names, emails and phone numbers replaced, unless "Remove Personal Details" is off (SUITE.md rule 5).

```swift
PersonalDetails.prepare()                    // at launch: fetches Apple's name model if it's missing
Form { PersonalDetailsSetting() }            // the Settings section
let labels = PersonalDetails.labels(for: evaluators.map(\.name))
let found = PersonalDetails.isOn() ? PersonalDetails.find(in: passages, labels: labels) : []
let checked = !PersonalDetails.isOn() || PersonalDetails.canFindNames(in: passages)
if ShareCheckSheet.needed(details: found, namesChecked: checked, nudge: nudge) { /* show ShareCheckSheet */ }
PersonalDetails.replace(found, in: note.text) // on a copy of the item, then build the AI text from the copy
```

Open the system share sheet from the sheet's `onDismiss`, not from `share`: "Before you share" is still closing then, and iOS won't show a second sheet. Set each evaluator's `name` to its label on that copy too. The check misses some names (lowercase ones, and names that are also words, such as Grace or Will), so never call the result anonymous. A new device or simulator may not have the name model yet: until it arrives, usually within a minute or so of `prepare()`, the sheet says "Names weren't checked".

## Mac backgrounds (0.8.1)

On the Mac the sidebar is light and the content area is darker, in light and dark mode. iPhone and iPad don't change.

```swift
NavigationSplitView {
    sidebarList.suiteMacSidebar()
} detail: {
    detail.suiteMacContent()
}
```

`StationPalette.groupedBackground` and `card` have their own Mac values to match, so views that already use them need no change.

## Fixed bottom buttons (0.8.3)

`.suiteBottomBar { button }` on a list or scroll view keeps a button at the bottom with no strip behind it: rows fade into the background just above it. Use it in place of `safeAreaInset(edge: .bottom)` with `.background(.bar)`, and pass `inSheet: true` in a sheet.

Where the list draws its own background, pass it: `.suiteBottomBar(background: Palette.groupedBackground) { … }`. An empty bar leaves no gap (0.8.4).

## What colors mean (0.8.4)

- **Severity colors** are for severity, and for task outcomes (green, yellow, coral). Nothing else uses them: not steps, people or status labels.
- **The app's highlight** is for the main button, what's selected, and what's current or in progress.
- **Neutral** (`StationPalette.unrated`) is for labels and anything that is off or not rated.
- `success`, `warning` and `errorText` are for icons and messages.
- `.severityChoice(value, isOn:)` draws a severity to choose; `.choice(fill:edge:isOn:)` draws an outcome the same way.
- Text on a full pastel is `ink`; on anything else it's `.primary`.

## Mac sheets (0.8.5)

Put `.suiteMacSheet()` on the page of every sheet, inside its `NavigationStack`, on any page pushed there, and on the Settings window's view. It gives them the content gray instead of the system's window color, which takes a tint from the desktop picture.
