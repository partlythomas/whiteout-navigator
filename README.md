# Whiteout

**Sound-based navigation when you can't see anything due to whiteout conditions. Especially handy on skis.**

A whiteout is when fog, falling or blowing snow, or flat light make the snow and the sky blend into one white. You lose the horizon, the shape of the terrain and every landmark, and with them your sense of direction, sometimes within a few metres.

In a whiteout you cannot see where you are going, and on skis you drift off course within a few hundred metres. The usual fix is to stop again and again to check the compass, the map or a GPS app. Whiteout lets you keep moving instead: pick a point on a topographic map, and the app tells you by sound alone when you veer off the straight line to it, which way to turn and when you are back on course. You react to what you hear and never need to stop, take out the phone or look at a screen.

> [!WARNING]
> Whiteout is a navigation aid, not a safety device. It does not replace a map, a compass, training or avalanche safety equipment. It guides you along a **straight-line compass course (kompasskurs)** to the target and knows nothing about the terrain in between: it does not warn about cliffs, sudden drops, cornices, steep slopes, avalanche terrain, open water or crevasses. Plan the route on the map before you go, choose targets so that the straight line between them is safe, and break a long route into short legs. GPS can be wrong or drop out, and batteries die faster in the cold.

## Who it is for

Ski tourers, mountain skiers and anyone who moves through open terrain where fog, snow or darkness can take away all sight, and who already knows how to plan a route with a map and a compass.

## Screenshots

| Map and target | Aim with the heading line | Navigation |
|---|---|---|
| <img src="docs/screenshots/map.png" width="220" alt="Topographic map with the yellow position arrow, the yellow heading line with distance labels and a red dashed line to the red target ring"> | <img src="docs/screenshots/aim.png" width="220" alt="Map with no target yet: the heading line shows 1.37 km at 057 degrees and a Set target button"> | <img src="docs/screenshots/navigation.png" width="220" alt="Black navigation screen: yellow arrow, Turn left 22 degrees, distance, Say direction and Stop buttons"> |

| Navigation (Norsk) | Offline maps | Settings |
|---|---|---|
| <img src="docs/screenshots/navigation-nb.png" width="220" alt="Navigation screen in Norwegian: Drei til høyre 45 degrees, 735 m, Si retning and Stopp buttons"> | <img src="docs/screenshots/offline-maps.png" width="220" alt="Offline maps: download this view, a complete and an unfinished area with Retry"> | <img src="docs/screenshots/settings.png" width="220" alt="Settings: language, dead band, arrival radius, distance calls, heading line, standing-still signal, sound"> |

## Features

- **Guidance by sound.** Tones or speech tell you to turn left or right and by how much, confirm when you are back on course, call out the distance on the way and signal when you arrive. It keeps working with the screen off and the phone in your pocket.
- **Topographic maps.** OpenTopoMap maps with contour lines, and offline areas you download before you go, so the map works without a signal.
- **Aim before you go.** Your position is a heading arrow, and the heading line shows where you point, with distance and degrees. Set the target with a long press on the map, or at the end of the heading line.
- **Made for the cold.** A high-contrast navigation screen with large text and big buttons.
- **English and Norwegian**, in text and in speech. Distances follow your phone's metric or imperial setting.
- **Private.** No account, no tracking, no ads. Your position, targets and settings stay on your phone.

## Get the app

Whiteout is on its way to the App Store; see [#9](https://github.com/partlythomas/whiteout-navigator/issues/9). Until then you can build it yourself (below). It needs an iPhone with iOS 17 or later.

## How to use it

1. **Before the trip**, open *Offline maps* and download the area you will ski in.
2. **Set a target**: long-press the map, or point the phone and tap *Set target* at the end of the heading line.
3. Tap **Start Navigation**, put the phone in your pocket and start moving.
4. **Listen.** A tone or a voice tells you to turn left or right. A short signal means you are back on course. Tap *Say direction* to hear where to go at any time.
5. At the target you hear the arrival signal. Set the next target for the next leg.

In *Settings* you choose how far off course you may go before the app speaks up (dead band), the arrival radius, how often it says the distance, tones or speech, and the volume. *Test sounds* plays every signal so you learn them before the trip.

The app asks for your location, also in the background, so navigation keeps going with the screen off. Use *Precise Location*: without it the position can be kilometres wrong.

## Build from source

You need a Mac with Xcode 26 or later.

1. Clone the repository and open `WhiteoutNavigator.xcodeproj` in Xcode.
2. Choose your iPhone or a simulator and press **Run**. For your own phone, pick your team under *Signing & Capabilities* first.

Background location and audio need a real phone for a full test. In debug builds, *Settings → Simulate navigation* plays a whole trip without moving.

## For developers

- `Packages/WhiteoutCore` – pure Swift logic: geometry, the navigation engine, cues, speech text in English and Norwegian, settings, storage, map tiles and the simulation. Its tests (Swift Testing) run on the Mac without a simulator:

  ```
  cd Packages/WhiteoutCore && swift test
  ```

  If the command line tools block the SwiftPM sandbox, use `swift test --disable-sandbox`.
- `App/` – the SwiftUI iOS app: map, audio, location and screens. `AppTests/` holds its unit tests and `UITests/` its UI tests. The UI tests launch the app with `-uiTesting`, so they need neither GPS nor the internet:

  ```
  xcodebuild -project WhiteoutNavigator.xcodeproj -scheme WhiteoutNavigator \
    -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' test
  ```
- `project.yml` – the [XcodeGen](https://github.com/yonaskolb/XcodeGen) definition of the Xcode project. The generated project is committed; run `xcodegen generate` only after you change `project.yml`.
- `scripts/readme-screenshots.sh` and `scripts/app-store-screenshots.sh` take the README and App Store screenshots on a simulator (they need the internet for map tiles). `scripts/make-app-icon.swift` draws the app icon.

### Releases

Every pull request to `main` gets a prerelease tag; merging creates the release tag. Versions come from [Conventional Commits](https://www.conventionalcommits.org): `feat:` bumps the minor version, `fix:` the patch and a breaking change the major, so commit messages and pull request titles must follow that format. The steps from a release tag to TestFlight and the App Store are in [docs/RELEASING.md](docs/RELEASING.md).

## Credits and licence

Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, SRTM. Map style © [OpenTopoMap](https://opentopomap.org) (CC-BY-SA).

Whiteout is released under the [MIT License](LICENSE).
