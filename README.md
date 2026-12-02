# Whiteout Navigator

iOS app that guides a skier to a point chosen on a topographic map using sound cues, so the phone can stay in a pocket in a whiteout. Spec: `.kiro/specs/create-an-ios-app-for/`.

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

Versions come from [conventional commits](https://www.conventionalcommits.org): `feat:` bumps the minor version, `fix:` the patch, a breaking change the major. A PR without such commits gets no release. The GitHub release is a version marker only; App Store / TestFlight builds are not part of CI yet.
