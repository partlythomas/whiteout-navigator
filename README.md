# Whiteout Navigator

In a whiteout you cannot see where you are going, and on skis you drift off course within a few hundred metres. The usual fix is to stop again and again to check the compass, the map or a GPS app. Whiteout Navigator lets you keep moving instead: you pick a point on a topographic map, and the app tells you by sound alone when you veer off the straight line to it, which way to turn and when you are back on course. You react to what you hear and never need to stop, take out the phone or look at a screen.

> [!WARNING]
> Whiteout Navigator is a supplement, not a replacement for a map, a compass, training or avalanche safety equipment. It guides you along a **straight-line compass course (kompasskurs)** to the target and knows nothing about the terrain in between: it does not warn about cliffs, sudden drops, cornices, steep slopes, avalanche terrain, open water or crevasses. Plan the route on the map before you go, choose targets so that the straight line between them is safe, and break a long route into short legs. GPS can be wrong or drop out, and batteries die faster in the cold.

Spec: `.kiro/specs/create-an-ios-app-for/`.

## Screenshots

| Map and target | Navigation | Navigation (Norsk) |
|---|---|---|
| <img src="docs/screenshots/map.png" width="220" alt="OpenTopoMap map with contour lines and a target flag, with Clear Target and Start Navigation buttons"> | <img src="docs/screenshots/navigation.png" width="220" alt="Black navigation screen: yellow arrow, Turn left 22°, 829 m, Say direction and Stop buttons"> | <img src="docs/screenshots/navigation-nb.png" width="220" alt="Navigation screen in Norwegian: Sving til høyre 45°, 733 m, Si retning and Stopp buttons"> |

| Offline maps | Settings |
|---|---|
| <img src="docs/screenshots/offline-maps.png" width="220" alt="Offline maps: download this view with 74 of 250 detailed tiles, a complete and an unfinished area with Retry"> | <img src="docs/screenshots/settings.png" width="220" alt="Settings: language, dead band, arrival radius, distance calls, standing-still signal, cue style, volume, test sounds"> |

The navigation screenshots come from the built-in simulation (debug builds: Settings → Simulate navigation). To take them again (needs the internet for map tiles):

```
TEST_RUNNER_SCREENSHOT_DIR=$PWD/docs/screenshots xcodebuild test -project WhiteoutNavigator.xcodeproj \
  -scheme WhiteoutNavigator -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:WhiteoutNavigatorUITests/ReadmeScreenshots
cd docs/screenshots && for f in *.png; do sips -Z 900 "$f" --out "$f"; done
```

## Layout

- `Packages/WhiteoutCore/Sources/WhiteoutCore` – pure Swift logic: geometry, navigation engine, cues, speech text (English and Norwegian), settings, storage, map tiles, simulation.
- `Packages/WhiteoutCore/Tests/WhiteoutCoreTests` – unit tests (Swift Testing), run on the Mac without a simulator.
- `App/` – the SwiftUI iOS app (iOS 17): map, audio, location, screens. `AppTests/` – its XCTest tests.
- `project.yml` – XcodeGen definition of the Xcode project. It builds the same `WhiteoutCore` sources as a framework target, so `Package.swift` and `project.yml` both point at that one folder.

## Build and test the core

```
cd Packages/WhiteoutCore && swift test
```

If the command line tools block the SwiftPM sandbox, use `swift test --disable-sandbox`. With only the Command Line Tools installed, tests use Swift Testing (`import Testing`), because XCTest needs full Xcode.

## Build the iOS app

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) and is also committed.

```
xcodegen generate
xcodebuild -project WhiteoutNavigator.xcodeproj -scheme WhiteoutNavigator \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Or open `WhiteoutNavigator.xcodeproj` in Xcode and press Run. Background location and audio need a real device for the full test (see `tasks.md`, task 37).

`xcodebuild test` runs the app unit tests (`AppTests/`) and the UI tests (`UITests/`). The UI tests launch the app with `-uiTesting`, so they need neither GPS nor the internet. A UI test run takes about two minutes.

## CI and releases

Same flow as the Partly Cloud Terraform modules, using [partly-cloud/create-release-action](https://github.com/partly-cloud/create-release-action):

- **Every PR to `main`** (`.github/workflows/test-and-prerelease-on-pr.yaml`): core tests, a check that the Xcode project matches `project.yml`, app build and tests on an iOS simulator (macOS runner). When all pass, a prerelease tag `<version>-rc-pr-<pr>-<sha>` and GitHub prerelease are created.
- **On merge** (`.github/workflows/tag-and-release-on-pr.yaml`): the PR's prereleases are deleted and a release tag `<version>` is created.

Versions come from [conventional commits](https://www.conventionalcommits.org): `feat:` bumps the minor version, `fix:` the patch, a breaking change the major. A PR without such commits gets no release. The GitHub release is a version marker only; App Store / TestFlight builds are not part of CI yet. The steps from a release tag to TestFlight and the App Store are in [docs/RELEASING.md](docs/RELEASING.md).
