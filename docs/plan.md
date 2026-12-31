# CheeseWiz build plan

The order of work for the app described in [design.md](design.md). Each phase is one or more pull requests; a phase is finished when its "finished when" line is true on `main` with CI green.

The app will be written by Claude models. "Opus" and "Fable" below are two of them, and name which one writes a phase.

## Status

| Phase | What | Model | State |
|---|---|---|---|
| 0 | Scaffold | Opus | finished 2026-12-29 |
| 1 | Data model, folding and removal | Fable; the probe needs the owner | in progress: the pass that folds doubles comes with sync |
| 2 | Cheese page, picker, tags, Contents, search | Opus | in the first beta, in one column; the wide page and the Mac's menus are to come |
| 3 | Photos | Opus | in the first beta |
| 4 | Regions and maps | Opus | in the first beta |
| 5 | Recipes, tastings, makes | Opus | in the first beta |
| 6 | Share and PDF | Opus | in progress |
| 7 | Themes, starter content, settings | Opus; Fable for photo licensing | in the first beta |
| 8 | iCloud sync on | Fable; needs the owner | in progress |
| 9 | Release | Opus; needs the owner | not started |

**The first beta** (December 2026) is for iPhone and iPad, in one column, on the device it is used on: sync, sharing and PDF, the wide page and the Mac app come after it. A book made in it has to be carried over when sync arrives, which is not built or tested yet.

A phase's reviewer is never on a weaker model than its writer. Fable takes the two phases where a mistake is expensive to find later: the data model, which CloudKit makes permanent, and sync itself. It also takes the photo-license check, where a wrong call ships in a paid app.

## Why sync is phase 8, not first

The design fixes the data model early because CloudKit's production schema cannot be changed once deployed. That permanence begins at the production deploy, which happens at release; the development environment can be reset whenever needed. So the app is built on a local store first, with a test from phase 1 that holds every model to CloudKit's rules, and the two-device work waits for the phase that needs the owner's devices anyway.

The risk accepted: a SwiftData or CloudKit surprise found in phase 8 could force a model change. Phase 1 carries a probe against that (see phase 1). The probe needs one Mac signed in to the developer team, not two devices.

## Conventions

Taken from [Deleks](https://github.com/smarks/deleks), whose `project.yml` is worth reading before phase 0: XcodeGen, Swift 6, a core Swift package tested with `swift test`, iOS 18, and the bundle id prefix. New here, with no Deleks example to copy: warnings as errors, the xcconfig files, a Mac destination, and CI on a macOS runner (Deleks tests its core package in a Linux container, where SwiftData does not exist).

- **XcodeGen**: `project.yml` is the source; the `.xcodeproj` is generated and not tracked.
- **Swift 6**, warnings treated as errors.
- **`CheeseWizCore`**, a Swift package, holds the models and every piece of logic that needs no screen: search, page order, seeding, folding, removal, PDF layout. Its tests run with `swift test` and are the fast layer.
- **One app, three platforms**: iPhone and iPad from the iOS destination, Mac as a native macOS destination (not Catalyst).
- **Minimum** iOS 18, iPadOS 18, macOS 15. Bundle id `com.origamisoftware.cheesewiz`.
- **Configuration**: `Config/Defaults.xcconfig` is tracked; `Config/Local.xcconfig` is not, and overrides team, bundle id prefix, Mac signing identity, display name, iCloud container and the sync switch. Sync is off by default.
- **Text**: every displayed string in the String Catalog, used through the symbol Xcode generates from its key (`Text(.contentsTitle)`), so a missing key does not compile. `CheeseWizCore` cannot see those symbols and names a key directly; `StringCatalogTests` checks that each one exists. US spelling.
- **Look**: views use theme names only; no raw colors or fonts outside `CheeseWizCore/Sources/CheeseWizCore/Theme/`. `SourceRulesTests` checks this and the text rule. In the app target it flags every string literal except accessibility identifiers, symbol names and preview names; one that is not displayed, such as a settings key, ends its line with `// not displayed`.
- **The store**: the app target reaches the book only through `Book`, which is made from a container and saves. No file in it names a model context, a query or a fetch, makes a container of its own, or uses Core Data; `SourceRulesTests` checks this, and `SourceRules.swift` lists what it looks for. A screen that held a context could fetch a page out of Deleted or destroy one that stands.
- **App icon**: drawn by `tools/icon/DrawIcon.swift` in the Notebook theme's colors, so it is changed there and not in the images. The script's first lines say how to run it.
- **Tracking**: one GitHub issue per phase, more where a phase splits.

## The gate

Every pull request, before merge, passes `tools/gate.sh`. Its steps:

| Step | What it runs |
|---|---|
| `project` | `xcodegen generate` |
| `core` | `swift test` in `CheeseWizCore`, and a build of `tools/icon` |
| `iphone` | unit and UI tests on an iPhone simulator |
| `ipad` | the launch, Home and map UI tests on an iPad simulator |
| `mac` | unit tests on macOS |
| `mac-ui` | UI tests on macOS |

From phase 8 there is one more: a compile of the sync-on configuration.

CI runs the same script on GitHub-hosted macOS runners, once per pull request, with Xcode 27.3 for the core and Mac steps and Xcode 26.6 for the simulator steps, so shared code has to build with both. iOS-only code meets Xcode 27.3 only when the gate runs on a Mac that has it. It does not run again on `main`: a pull request is merged only when it is up to date with `main`, so what CI tested is what `main` becomes. Nothing on GitHub enforces that; whoever merges checks it.

macOS asks for a password before it lets UI tests drive a Mac, so `mac-ui` runs on a developer's own Mac only after `sudo automationmodetool enable-automationmode-without-authentication`. Without that the step fails and says so, and CI's run of it is the one that counts.

There is no separate lint tool; warnings-as-errors and `SourceRulesTests` stand in for one, and that absence is stated in reports, not counted as a pass.

## Uploading to TestFlight

The first build uploaded is the complete first version, phases 1 to 8. Builds from TestFlight use the production CloudKit environment, so the schema is promoted from development to production before that upload. A promoted schema can only be added to, never changed.

1. Once: sign Xcode in to the Apple developer account, and set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`. If that file was copied from the example, remove its `BUNDLE_ID_PREFIX` line, because the app in App Store Connect has the prefix from `Defaults.xcconfig`.
2. Run `tools/upload_testflight.sh --check`. It archives the iPhone and iPad app from `main` as it is on GitHub, whatever the checkout holds, and checks the archive without uploading it. To sign it, Xcode may register the app id, certificates and provisioning profiles with Apple.
3. Run `tools/upload_testflight.sh`, which does the same and uploads it. App Store Connect must already have an app record for the bundle id.

## Phases

### 0 · Scaffold (Opus)

`project.yml`; the app target for iOS and macOS; test targets; `CheeseWizCore`; the two xcconfig files and an example for `Local`; the String Catalog; the `Theme` type with Notebook and Plain and the test that forbids raw colors and fonts in views; the CI workflow; `README.md` with build steps; `PRIVACY.md`; one placeholder SwiftData model saved and fetched in a `CheeseWizCore` test, to prove that `swift test` can exercise SwiftData before phase 1 depends on it.

Finished when: the launch UI test passes on an iPhone simulator, an iPad simulator and the Mac, each showing one themed placeholder page; the placeholder model test passes under `swift test`; and CI is green. If SwiftData cannot be tested under `swift test`, the core tests move to `xcodebuild test` and this plan is amended in the same pull request.

### 1 · Data model, folding and removal (Fable; the probe needs the owner)

The SwiftData models in the design's table, with their delete rules. The test that every property is optional or defaulted, every relationship optional with an inverse, and nothing unique. The attribute-kind configuration file. Name folding. Page order. Search matching and ranking. Deleting by `Removal`: the Deleted list, restore and permanent deletion. Starter seeding with receipts. The fold-and-removal pass.

The pass is tested against two and three stores standing in for devices, covering at least:

- both devices seed, then meet in either order, and end in the same state;
- three devices each seed;
- a tasting logged on a copy after another device folded it;
- a text changed on a folded copy, with the keeper's unchanged, and with both changed;
- three copies of a starter cheese, the description changed on the two that fold: the one created first supplies it;
- a starter cheese deleted on one device and edited on another;
- a user-made cheese deleted on one device and edited on another;
- a cheese deleted on two devices and restored on one, with the other's removal arriving after the restore;
- a starter attribute unticked and ticked again, on one device, and with the two actions made on different copies;
- a starter photo deleted on one device, with a second copy of the starter set arriving later;
- an attribute value deleted in Settings → Lists and typed again, on one device, and with another device's older seeded copy arriving later;
- a seeded value renamed and then deleted, with another device's seeded copy arriving later;
- a value deleted, then another value renamed to its name;
- a value renamed after a fold, then its old name typed again;
- two values merged by hand on one device while another device, apart, ticks the one merged away;
- the same two values merged by hand in opposite directions on two devices;
- a value renamed to another's name and merged on one device, with the rename reaching a second device before the merge mark;
- a value deleted on one device while another device, apart, ticks it;
- a typed value that is the keeper of a seeded copy is deleted, with the fold known to the deleting device, and unknown to it;
- a tag deleted on one device while another device, apart, made a tag of the same name: the second tag stands with its ticks, whichever arrives first, the first tag's record or its removal, and whichever tag was created first; a tick made on the keeper after a fold goes with the keeper when it is the one deleted;
- a value unticked on a cheese whose tick a folded copy holds;
- the same tag typed on two devices;
- a device that seeds late after a deletion;
- a page deleted permanently, with a folded copy already present, and with another device's copy of it arriving later;
- a starter cheese deleted permanently, then restored from Settings → Starter cheeses, with a starter photo and a starter attribute removed from it earlier staying removed;
- a later starter version adding only its new keys, and nothing that was removed;
- the pass run twice in a row, the second run changing nothing;
- a first launch with sync off;
- a folded copy whose default photo is one the user added, with the keeper's default none, a starter photo, and a photo of the user's own; and two such copies, the one created first supplying it;
- a target whose latest removal carries an action this version does not know: the pass destroys no photo and changes no tick for it, and seeding skips it.

Where a rule in the design cannot be made to hold, the design is changed in the same pull request.

**The probe** (required; needs the owner's Mac with Xcode signed in to the developer team): the phase 1 models loaded against a private CloudKit development container, the schema initialized from them, one record with a photo saved and read back, a date saved and read back to find how finely CloudKit keeps it (rule 3 orders removals by date, one second apart at the least), and the import and account events the design relies on observed. What it finds is written into the design. If that Mac is not signed in, this is the first thing asked of the owner; phases 2 to 7 go ahead meanwhile, at the risk stated above.

Finished when: all of the above is covered by `swift test`, with no screens, and the probe has run or is recorded as waiting on the owner.

### 2 · Cheese page, picker, tags, Contents, search (Opus)

The cheese page on iPhone and on Mac and iPad, without photos or map (placeholders hold their space). Name and description editing. The attribute picker. The tags field. Contents as a list with grouping and the Show filter. Search with result rows. New cheese, delete, the Deleted list, restore, delete permanently. A first launch opening on page 1; an empty book opening on Contents. Page turning and reopening on the last page read. Mac menus and shortcuts.

Finished when: UI tests make a cheese, pick attributes, add an existing and a new tag, find the cheese by search and by Contents, delete it, restore it, and delete it permanently, on iPhone simulator and Mac.

### 3 · Photos (Opus)

Import from the Photos picker, the camera (iOS), Files, drag and drop, and Continuity Camera (Mac). Thumbnail and capped original. Capture date and location from the file. The three page thumbnails, the default image, the gallery with select, delete, sort and export, and the zoom viewer.

Finished when: UI tests add a fixture photo, make it the default, sort the gallery, open the viewer and delete a photo, on both platforms.

### 4 · Regions and maps (Opus)

Place lookup when a region is added. The page map with a pin per region. Expand and collapse of image and map across the media area. Show in Maps. Atlas in Contents. The row that names regions the map could not place.

Finished when: UI tests add a region from a stubbed lookup and see its pin on the page and in Atlas; expand and collapse are exercised on both platforms.

### 5 · Recipes, tastings, makes (Opus)

The recipe gallery; the recipe page with its kind and its cheeses; linking an existing recipe; minus asking whether to take a recipe off the cheese or delete it; the Recipes section of Contents, which also lists recipes with no cheese; recipes in Deleted with Restore. Tastings with ratings and the page's summary line. Batches with their journal, verdict and aging. Photos on tastings and journal entries, shown in the cheese's gallery too.

Finished when: UI tests add a dish, a make recipe, a tasting and a batch with a journal entry; the page summary and Contents marks reflect them; a recipe taken off its only cheese is still found in Contents; a deleted recipe is restored.

### 6 · Share and PDF (Opus)

The PDF renderer in `CheeseWizCore`, using the theme. Cheese, recipe and batch PDFs. The share sheet, share options, and on Mac Export as PDF and Print.

Finished when: unit tests check each PDF's page count and text; UI tests reach the share sheet on iPhone and export a file on Mac.

### 7 · Themes, starter content, settings (Opus; Fable for photo licensing)

Notebook finished to the wireframe's look, without a paper texture; Plain; the theme setting; Dynamic Type, Dark Mode and Increase Contrast in both themes. The forty starter cheeses with attributes, regions and descriptions. Starter photos chosen under the design's license rule, with the manifest, which is the repository's credits, and the Photo credits screen made from it. Seeding wired to first launch, the starter offer on an empty book, and the pass run at launch and on return to the foreground. Settings: Appearance, iCloud (for now, the size of the book on this device), Lists (rename, merge and delete; a rename onto a name already in the list offers the merge, and declining it cancels the rename), Starter cheeses, Photo credits, Privacy policy, About.

Finished when: a first launch shows forty cheeses, all but two with photos, and every photo's credit; the manifest test fails on any photo lacking an author, a license from the accepted list, a license link, a source URL, or a note of what was changed; UI tests run the cheese page at the largest text size and in Dark Mode, in both themes.

### 8 · iCloud sync on (Fable; needs the owner)

The iCloud entitlement and container, the remote notifications background mode, and the development schema initialized from the models so that every record type and field exists. The sync switch on. The iCloud state, in the toolbar, at the foot of Contents on iPhone and in Settings, driven by account status and by the Core Data container's sync events, or by account status alone if those events cannot be had under SwiftData. Seeding gated on the first import, with the "checking iCloud" row shown meanwhile and the timed fallback. The pass run after each import. What signing out and switching accounts do to the local book, and how conflicts merge: both established on devices. The design's iCloud sync section rewritten from what was found. CI compiles the sync-on configuration from here on.

The two-device checklist, written here and run by the owner on an iPhone and a Mac signed in to one iCloud account, covers at least: a second device's first launch (no doubled starter cheeses); both devices first launched offline, one of them editing its copy of a starter cheese, then both connecting (folding on real devices); an edit on one device appearing on the other; a photo syncing; edits made on both while offline; a delete and a restore; a tasting deleted on one device and edited on the other while apart; a page deleted permanently on one device while the other, offline, added a tasting to it; a tag added on both; signing out and back in; switching accounts.

Finished when: the checklist passes, and the design's iCloud sync section describes what was observed.

### 9 · Release (Opus; needs the owner)

Screenshots, privacy policy page, the App Store listing at $0.99, a TestFlight round, submission. The name check comes before the listing is created.

Finished when: the app is on the App Store.

## What needs the owner

- A decision on the three open items in the design: what "download from GitHub" covers, the name, CC BY-SA photos.
- Phase 1's probe: the owner's Mac with Xcode signed in to the developer team.
- The first TestFlight build, after phase 8: Xcode signed in to the Apple developer account, and an app record in App Store Connect.
- Phase 8: an iPhone and a Mac on one iCloud account.
- Phase 9: App Store Connect (the Paid Apps agreement, the listing, the price), and the submission itself.
