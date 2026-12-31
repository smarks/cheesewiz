# CheeseWiz

A cheese notebook for iPhone, iPad and Mac: one page per cheese with photos, a region map, attributes, tags, recipes, and logs of what you tasted and made, synced across your own devices through iCloud.

**Status: in beta.** The app builds and runs on all three. It opens on a home page with your ratings, in a book of forty cheeses with photos, a region map, tags, tastings, makes and recipes. Sync through iCloud and sharing are not built yet. The [build plan](docs/plan.md) says what comes next.

- [Design](docs/design.md)
- [Build plan](docs/plan.md)
- [Wireframe](docs/wireframe.png) ([source](docs/wireframe.html)), and that of [Home and Contents](docs/home-wireframe.png) ([source](docs/home-wireframe.html))
- [Privacy policy](PRIVACY.md)

## Build it yourself

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). CI builds the Mac app with Xcode 27.3 and the iPhone and iPad app with Xcode 26.6; Xcode 26 is the oldest that can read the project, and versions before 26.6 are not tested.

```bash
git clone https://github.com/smarks/cheesewiz.git
cd cheesewiz
xcodegen generate
open CheeseWiz.xcodeproj
```

Choose My Mac or a simulator beside the run button, and run. Nothing needs setting up for either. To try things without touching the book the app keeps, add `-fixtureBook cheeses` to the scheme's launch arguments. It opens a small book kept in memory only; a release build does not have it.

To run it on your own iPhone or iPad:

1. Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`, which git ignores.
2. Set your own `DEVELOPMENT_TEAM` and `BUNDLE_ID_PREFIX` in it.
3. Run `xcodegen generate` again, choose the device, and run.

With a free Apple ID, the copy on an iPhone or iPad stops opening after seven days; run it from Xcode again to renew it.

## Test it

`tools/gate.sh` runs every check a pull request has to pass, and CI runs the same script. `tools/gate.sh core` runs only the fast ones. The steps are listed at the top of the script.

The simulator steps need an iPhone 17 and an iPad Pro 13-inch (M5) simulator. The last step, `mac-ui`, drives the Mac's own screen; on a Mac that asks for a password before allowing that, it stops and says what to run first.

## Price

CheeseWiz will cost $0.99 on the App Store. It is free to anyone who builds it from this repository; the design's "Free build from GitHub" section says what a self-built copy can and cannot do.

## License

The code is under the MIT license (see [LICENSE](LICENSE)). The starter photos keep their own licenses, each listed with its author and source in [StarterPhotos.json](CheeseWizCore/Sources/CheeseWizCore/Resources/StarterPhotos.json). Most of the sizes of the starter regions on the map are worked out from region boundaries © OpenStreetMap contributors, available under the [Open Database License](https://www.openstreetmap.org/copyright).
