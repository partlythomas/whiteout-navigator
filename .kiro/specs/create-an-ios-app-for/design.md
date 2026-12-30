# Design: Whiteout Navigator (iOS)

## 1. Overview

**Purpose.** In a whiteout a skier drifts off course within a few hundred metres, and the usual remedy is to stop again and again to check the compass, the map or a GPS app. This app lets the skier keep moving: it compares the direction of travel with the straight line to a target picked on a topographic map and reports the difference by sound alone, so the skier reacts to what they hear without stopping or looking at a screen. Keeping the phone in a pocket follows from that; it is not the goal.

**Limits, by design.** The app is a supplement to a map, a compass, training and avalanche safety equipment, never a replacement. It guides along a **straight-line compass course (kompasskurs)** from the current position to the target and has no model of the terrain in between: no cliffs, sudden drops, cornices, steep or avalanche terrain, open water or crevasses. The skier must plan a safe line on the map, pick targets so that the straight line between them is safe, and split a long route into short legs (one target at a time). These limits are stated in the first-launch notice, the About screen and the README (R7.5).

**Structure.** A greenfield SwiftUI app (iOS 17+, iPhone, Swift 5.9+, no third-party runtime dependencies except none required). The design splits the app into a pure, unit-testable **guidance core** (geometry, state machine, cue selection) and thin **platform adapters** (Core Location, Core Motion/heading, AVAudioEngine, speech, MapKit, file storage). The core takes a stream of position/heading samples and emits `Cue` values; the audio layer turns `Cue` values into sound.

```
 CLLocationManager ─┐                       ┌─> CueScheduler ─> AudioEngine (stereo tones)
 Heading (compass) ─┴─> GuidanceEngine ─────┤
                        (pure core)         └─> SpeechAnnouncer (AVSpeechSynthesizer)

 MapScreen (SwiftUI + MapKit) ─ sets ─> TargetStore (persisted)
 OfflineTileStore (MBTiles-like files) ─ serves ─> MKTileOverlay subclass
```

## 2. Decisions

| Topic | Decision | Reason |
|---|---|---|
| Map source | OpenTopoMap raster tiles (`https://tile.opentopomap.org/{z}/{x}/{y}.png`) downloaded to local storage | Free, shows contours, no account. Respect its usage policy: download only user-selected areas, zoom 10–15, throttled, with attribution shown in the map and About screen. |
| Map rendering | MapKit `MKMapView` (wrapped in `UIViewRepresentable`) with a custom `MKTileOverlay` subclass that reads from disk first | Native, works offline with own tiles, supports long-press gesture and annotations. Apple base map hidden by `canReplaceMapContent = true`. |
| Direction source | GPS course when speed ≥ 0.5 m/s, compass (true heading) otherwise, but only while the app is on screen | Matches R5. GPS course is correct even if the phone is in a pocket at any angle; the compass is not, so it drives no cues off screen. |
| Cue style | Stereo tones by default; speech optional | Matches R4/R8. |
| Concurrency | Swift Concurrency (`AsyncStream`, actors); `@MainActor` for view models | Simple data flow, easy tests. |
| Persistence | `Codable` JSON in Application Support (target, settings, area list); tiles as files | Small data; no database needed. |
| Background | `UIBackgroundModes`: `location`, `audio` | Required for R3.3. |

## 3. Module layout

```
WhiteoutNavigator/
  App/                WhiteoutNavigatorApp.swift, AppEnvironment.swift (wiring)
  Core/               (no UIKit/CoreLocation imports except CLLocationCoordinate2D-free value types)
    Geo.swift                 bearing, distance, angle normalisation
    GuidanceEngine.swift      state machine
    CueModel.swift            Cue, CueUrgency, CueSide
    Settings.swift            GuidanceSettings (Codable)
  Platform/
    LocationService.swift     CLLocationManager wrapper -> AsyncStream<Sample>
    AudioCueEngine.swift      AVAudioEngine, tone synthesis, panning
    SpeechAnnouncer.swift     AVSpeechSynthesizer
    Persistence.swift         JSON store
  Maps/
    OfflineTileStore.swift    tile files on disk, path scheme z/x/y.png
    OfflineTileOverlay.swift  MKTileOverlay subclass, disk-first, no network when offline
    TileDownloader.swift      throttled URLSession downloader, resumable, cancellable
    TileMath.swift            lat/lon <-> tile indices, tile count/size estimate
  UI/
    MapScreen.swift           map, target pin, Start button
    GuidanceScreen.swift      high-contrast active screen
    OfflineAreasScreen.swift  select area, download, list, delete
    SettingsScreen.swift
    TestSoundsScreen.swift
    SafetyNoticeView.swift
Tests/
  GeoTests, GuidanceEngineTests, CueMappingTests, TileMathTests, PersistenceTests
```

## 4. Core types

```swift
struct Coordinate: Codable, Equatable { var lat: Double; var lon: Double }

struct Sample {            // one input tick
    var time: Date
    var position: Coordinate?        // nil when no fix
    var horizontalAccuracy: Double   // metres
    var speed: Double                // m/s, <0 means unknown
    var course: Double?              // degrees true, GPS course
    var compassHeading: Double?      // degrees true
    var compassAccuracy: Double?     // degrees, <0 = invalid
    var fixTime: Date?               // when the GPS fix was measured; nil = new fix at `time`
}

enum Side { case left, right }
enum Urgency { case small, medium, large }   // 10–30, 30–60, >60 degrees

enum Cue: Equatable {
    case guidanceStarted, guidanceStopped
    case turn(Side, Urgency)
    case turnAround
    case onCourseTick, backOnCourse
    case standingStill               // optional, R5.5
    case directionUnreliable
    case signalLost, signalRestored, lowAccuracy
    case arrived
    case speak(String)               // free text, e.g. "say direction"
    case distanceCall(Int)           // metres, always spoken (R6.1)
    case targetReached               // always spoken after .arrived (R6.2)
}

struct GuidanceSettings: Codable {
    var deadBandDegrees = 10.0      // 5...30
    var arrivalRadiusMetres = 25.0  // 10...100
    var distanceAnnounceMetres: Int? = 200   // nil = off, 100, 200, 500
    var cueStyle: CueStyle = .tones          // .tones | .speech
    var cueVolume = 0.8
    var language: LanguageChoice = .system   // system | english | norwegian (R11)
    var stillSignalEnabled = false           // R5.5
    var stillSignalSeconds = 15              // 5, 10, 15, 30, 60
}
```

## 5. Geometry (`Geo.swift`)

- `distance(a, b)`: haversine, Earth radius 6 371 008.8 m.
- `bearing(from a, to b)`: initial great-circle bearing, result in [0, 360).
- `courseError(heading, bearing)`: `((bearing - heading + 540).truncatingRemainder(dividingBy: 360)) - 180`, giving (−180, 180]. Negative = Target on the left (turn left); positive = right.
- Magnetic correction: `CLHeading.trueHeading` is used (needs location services); if it is negative (invalid) the compass is treated as unreliable.

## 6. GuidanceEngine (state machine)

A struct with one main method: `mutating func process(_ s: Sample, target: Coordinate, settings: GuidanceSettings) -> [Cue]`. The current time is the sample's `time`. It keeps, among others: `lastFixTime`, `signalLost`, `lastSignalLostCue`, `lastFixStamp`, `insideCount`, `inDeadBand`, `lastTick`, `lastTurnCue`, `lastBucket`, `lastLowAccuracy`, the standing-still anchor and `arrived`.

**Distinct fixes:** a `Sample` carries `fixTime`, when its GPS fix was measured (`SampleCombiner` sets it from `CLLocation.timestamp`). Compass updates re-send the same fix with a newer `time`, so counters that mean "fixes" (arrival confirmation, the standing-still average) only advance when `fixTime` is newer than the last one. Samples without `fixTime` (tests, simulation) count as a new fix at their `time`.

Per sample, in order:

1. **No fix / stale (R7.1, R7.2):** if `position == nil` and more than 15 s have passed since the last fix, emit `.signalLost`, then again every 30 s while the loss lasts; return. On the first fix after a loss, emit `.signalRestored`.
2. **Accuracy (R7.3):** if `horizontalAccuracy > 50`, emit `.lowAccuracy` at most once per 60 s and return.
3. **Arrival (R6.2, R6.3):** a distinct fix that is within the arrival radius and has `horizontalAccuracy ≤ max(radius, 30 m)` raises `insideCount`; any fix outside, or less accurate than that, resets it to 0. The 30 m floor is there because 15–30 m is normal under trees or in a whiteout, and a stricter rule would mean never arriving with a small radius. At 2 consecutive such fixes, emit `.arrived` then `.targetReached`, mark `arrived` and return. The caller ends navigation after `arrivalStopDelay` (6 s).
3b. **Nearly there (R6.5):** the first time the distance is ≤ 2 × radius, emit `.nearTarget` (always spoken: "Nearly there" / "Nesten fremme"). It is re-armed only after moving more than 3 × radius away.
4. **Distance announcements (R6.1):** compute `bucket = floor(distance / interval)`. When `bucket` drops below the last one, emit `.distanceCall(metres rounded to 10)` and update it. The first sample sets the bucket without a call.
5. **Standing still (R5.5):** keep an anchor position. While the fix stays within `r = min(25, max(10, horizontalAccuracy))` metres of the anchor, the skier counts as standing, and the anchor is the average of the first three distinct fixes, then stays put. Leaving the circle moves the anchor to the new fix and restarts the timer. If `stillSignalEnabled` and the reported speed is below 0.8 m/s, emit `.standingStill` once, when `stillSignalSeconds` have passed since the anchor was set. After that, while the app is not on screen, the stop is a break: course cues (step 7) are skipped until the fix leaves the circle. On screen they keep playing, since the skier is aiming with the phone. This runs before the heading check, so it also plays when the compass is unreliable.
6. **Heading choice (R5):** if `speed ≥ 0.5` and `course != nil` use `course`; else if `compassAccuracy` is valid and ≤ 25° use `compassHeading`; else emit `.directionUnreliable` (at most once every 30 s) and return.
7. **Course error (R4):** `e = courseError(heading, bearing)`; `a = |e|`.
   - `a > 150`: emit `.turnAround` (repeat every 3 s).
   - `a > deadBand`: urgency = small (<30), medium (<60), large (≥60). Emit `.turn(side, urgency)` when `now - lastTurnCueTime ≥ interval(urgency)`; intervals: small 2.5 s, medium 1.5 s, large 0.8 s. `inDeadBand = false`.
   - `a ≤ deadBand`: if previously outside, emit `.backOnCourse` once. Otherwise emit `.onCourseTick` if `now - lastTickTime ≥ 4 s`.
   - Hysteresis: re-entering the dead band requires `a ≤ deadBand − 2°`; leaving requires `a > deadBand`. This stops flapping at the edge.
8. **Smoothing:** the course error input is smoothed with a short exponential filter (α = 0.5) on the unit vector of the heading to avoid wrap-around artefacts. Samples at 1 Hz are enough; the engine is also called by the heading stream at up to 5 Hz, and the interval limits above prevent over-triggering.

"Say direction" (R5.3) calls `engine.describe(...)`, which returns `.speak("Turn left, 20 degrees, 340 metres")`, `"On course, 340 metres"`, etc., independent of the dead band cooldowns.

## 7. Audio (`AudioCueEngine`)

- `AVAudioSession` category `.playback`, mode `.default`, options `[.duckOthers, .interruptSpokenAudioAndMixWithOthers]`. Activate when guidance starts; deactivate with `.notifyOthersOnDeactivation` on stop (R8.1).
- One `AVAudioEngine` with `AVAudioPlayerNode` → `AVAudioMixerNode`. Tones are synthesised into `AVAudioPCMBuffer`s at start-up (no asset files), mono at 44.1 kHz with 5 ms attack/release envelopes.
- Panning: `playerNode.pan = -1` (left) or `+1` (right); centre (0) for centre cues.
- Cue sound table (frequency in Hz, rhythm as on/off ms). Left and right differ in pan AND rhythm (R4.8):

| Cue | Pan | Pitch | Pattern |
|---|---|---|---|
| turn left, small | −1 | 600 | 1 beep 200 ms |
| turn left, medium | −1 | 800 | 2 beeps 120 ms, gap 80 |
| turn left, large | −1 | 1000 | 3 beeps 100 ms, gap 60 |
| turn right, small | +1 | 600 | 1 beep 200 ms, then 1 short 60 ms click |
| turn right, medium | +1 | 800 | 2 beeps 120 ms, gap 80, then click |
| turn right, large | +1 | 1000 | 3 beeps 100 ms, gap 60, then click |
| turn around | 0 | 400→300 sweep | 600 ms down-sweep, twice |
| on-course tick | 0 | 500 | 40 ms, 30% volume |
| standing still | 0 | 440 then 330 | 120 ms, gap 120, 180 ms, 60% volume |
| back on course | 0 | 700→1000 | 250 ms up-sweep |
| arrived | 0 | 800/1000/1200 | 3 rising notes |
| signal lost | 0 | 300 | 3 low 300 ms beeps |
| signal restored | 0 | 1000 | 2 short beeps |
| low accuracy | 0 | 350 | 1 beep 500 ms |
| direction unreliable | 0 | 350/350 | 2 beeps 150 ms alternating with 450 |
| started / stopped | 0 | up/down sweep | 300 ms |

- **Mono fallback (R4.9):** core `AudioOutput.isMono` decides from the current route: mono when any output is Bluetooth hands-free, or when every output that reports its channels has one (a single AirPod, a mono speaker); outputs that report nothing count as stereo. Then turn cues use a pitch glide: left falls, right rises, same urgency rhythms.
- **Scheduling:** `CueScheduler` holds a single playing slot. Priority: safety (`signalLost`, `signalRestored`, `lowAccuracy`, `arrived`, `directionUnreliable`, start/stop) > speech (distance calls, "Target reached", free text) > turn cues > ticks, oldest first within a priority. So the arrival tone always plays before "Target reached", and a queued "signal lost" goes before a distance call. Nothing is released while speech plays. Only turn and tick tones older than 2 s are dropped; safety cues and speech always wait their turn.
- **Volume:** `cueVolume` scales `mainMixerNode.outputVolume`; users can also raise device volume. A "Test sounds" screen has a Tones list (every row of the table, always as tones) and a Speech list built from `SpeechText.examples()`, which also asks the real engine for each "Say direction" answer so the examples cannot drift from what guidance says.
- **Cue style = speech (R8.3):** `SpeechText.text(for:error:)` (core, unit-tested) maps each cue to words: turns become "Left 30" / "Right 45" using the current absolute error rounded to 5°, and the other cues become short phrases ("Turn around", "On course", "Standing still", "GPS signal lost", ...). The on-course tick and the arrival tone stay tones. Spoken turns are at least 3 s apart. Test sounds uses the same path with example errors (20°, 45°, 80°). `AVSpeechSynthesizer` uses `AVSpeechSynthesisVoice(language:)`, defaulting to the system language and falling back to English.
- **Interruptions:** observe `AVAudioSession.interruptionNotification` and `routeChangeNotification`; on interruption end, restart the engine and replay nothing stale. On headphones unplugged, the route moves to the speaker automatically and playback continues (no pause).

## 8. Location and background (`LocationService`)

- `CLLocationManager` with `desiredAccuracy = kCLLocationAccuracyBest`, `distanceFilter = kCLDistanceFilterNone`, `activityType = .otherNavigation`, `allowsBackgroundLocationUpdates = true`, `pausesLocationUpdatesAutomatically = false`, `showsBackgroundLocationIndicator = true`.
- `startUpdatingHeading()` with `headingFilter = 5`; `headingOrientation = .portrait`. `CLHeading.headingAccuracy` feeds `compassAccuracy`. The heading calibration prompt is suppressed (`shouldDisplayHeadingCalibration` returns false) because a pop-up cannot be handled in a whiteout; instead the unreliable cue fires.
- Authorization flow (R10.2): the first locate-button tap or the first guidance start → `requestWhenInUseAuthorization()`; guidance start then also calls `requestAlwaysAuthorization()`. Once authorized, passive location updates start for the map. If denied, an explanatory view with a button to `UIApplication.openSettingsURLString` is shown (R10.3). Guidance still works with "When In Use" because the background location indicator is allowed; the Always prompt is requested but not required.
- Locate button (R1.7): a 60×60 pt button in the map's top-right corner sets `MKMapView.userTrackingMode` to `.follow`, then `.followWithHeading`, then `.none`. MapKit's `didChange mode` callback resets the button when the user pans.
- Samples are merged by `SampleCombiner` (core, unit-tested): latest fix + latest compass reading, emitted on each location update, on heading changes and by the watchdog. A fix older than 2 s (`CLLocation.timestamp`) is sent as `position: nil`, so compass callbacks during a GPS outage never re-send the old position as current and the 15 s "signal lost" warning still fires (R7.1). All `LocationService` state is touched only on the main actor (delegate callbacks and the watchdog task). Location errors are logged with `os.Logger`. `stop()` resumes the passive map updates so the map's position stays fresh after a trip.
- `GuidanceController.start` uses a `starting` flag across the permission prompt, so a second tap cannot launch a second run.
- A watchdog `Task` ticks every second; it feeds a "no new fix" sample so signal-loss (15 s) is detected even when no updates arrive.
- The app disables the idle timer only while the guidance screen is visible and keeps running with the screen locked (`audio` + `location` background modes). The guidance engine runs from the location callback, which continues in the background.
- Battery (R7.4): the app neither reads, speaks nor shows the battery level.
- Stop and Say direction (R3.5, R5.3) are on-screen buttons only. Headset / remote commands were removed: iOS routes them only to an app that is playing audio, which would need a silent stream all trip. Battery wins (see Out of Scope).
- Precise Location (R10.4): after authorization, `accuracyAuthorization == .reducedAccuracy` triggers `requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Navigation")` (purpose text in `NSLocationTemporaryUsageDescriptionDictionary`, English and Norwegian). If it stays reduced, `start` returns `.reducedAccuracy` and a screen explains how to turn Precise Location on.
- Testability: `GuidanceController` talks to `LocationSource`, `CueAudio` and `Speaker` protocols (`App/Platform/Ports.swift`). The app passes the real classes; `GuidanceControllerTests` passes fakes to check double start, permission results, the arrival stop, stop during the arrival delay followed by a restart, and the speech-language fallback. The arrival stop timer only fires if its wait really finished, so a cancelled timer can never stop a later run.

Battery budget (R9): GPS at best accuracy plus a single audio engine running idle dominates. While navigating, the audio engine keeps running between cues: in the background iOS may refuse to restart a stopped engine with a mixable session, and cues were lost with the phone in a pocket (#35). Outside navigation (Test sounds) it is stopped when idle for > 5 s. Screen off means no map rendering. Target ≤ 10%/h is validated on device (see Testing).

## 9. Offline maps

- **Tile storage:** `Application Support/Tiles/<z>/<x>/<y>.png`, plus `areas.json` listing `OfflineArea { id, name, bounds (south, west, north, east), minZoom = 10, maxZoom = 15, tileCount, bytes, createdAt }`. Tiles shared by overlapping areas are reference-counted through the area list: deleting an area removes only tiles not covered by other areas.
- **`TileMath`:** converts bounds → tile ranges per zoom with Web Mercator formulas, returns total tile count; size estimate = count × 20 KB average. OpenTopoMap forbids saving more than 250 tiles at zoom 13 or higher for offline use, so `isAllowed` caps an area at 250 detailed tiles (z13–15); overview zooms 10–12 do not count. That is roughly 6 × 6 km at 61° N. The screen shows "Detailed tiles: n of 250" and blocks larger areas.
- **Area records:** every read-modify-write of `areas.json` in `OfflineTileStore` holds one lock, because the downloader (its own actor) and the screens (main actor) both write it. The area being downloaded has no Delete action; deleting it is a cancel. The downloader checks every 10 tiles that its area still exists and saves the final record with `onlyIfPresent`, so a deleted area is never brought back.
- **`TileDownloader`:** `actor` using `URLSession` with a 100 ms delay between requests and the app User-Agent. It skips tiles already on disk (counting their size), retries each failed tile 3 times with backoff, accepts only PNG/JPEG bytes, reports `DownloadProgress(done, failed, total, bytes)` through a progress closure, and supports cancel (a cancelled area is removed). Re-running the same area, as the Retry button does, keeps its id and fetches only missing tiles.
- **`OfflineTileOverlay: MKTileOverlay`** (OpenTopoMap at all times, R1.4): `loadTile` reads the downloaded areas, then the browse cache (`Caches/WhiteoutNavigatorTiles`, which iOS may clear), then fetches `https://{a,b,c}.tile.opentopomap.org/z/x/y.png` through a shared `URLSession` (2 connections per host, app User-Agent) and saves the tile to the cache. This is ordinary viewing, which OpenTopoMap allows. Offline, a missing tile is cut from a coarser saved tile up to 4 zoom levels up and enlarged (R2.3). With nothing saved the tile fails and stays blank (MapKit retries it later). `canReplaceMapContent = true`, so Apple's map never shows, not even while tiles load. `minimumZ = 3`, `maximumZ = 17`.
- A coordinate-only Target is accepted where no map is saved, with a warning (R2.5).
- **Tile safety:** only bytes that start with a PNG or JPEG signature are saved or shown. Anything else (a captive-portal page served with HTTP 200, an error body) counts as a failed tile: the downloader marks the area incomplete and the overlay falls back to a coarser saved tile. With no network (`NWPathMonitor`), the overlay answers from disk at once. Online requests time out after 6 s, then fall back the same way.
- **Browse cache policy (decision):** the cache is an ordinary viewer cache: it holds only tiles the user actually viewed, at most 2,000 tiles (about 40 MB), each kept at most 7 days, pruned at launch. It never prefetches. It cuts repeat requests to OpenTopoMap's server, which helps the server. Its offline use is a side effect, not a download feature; the deliberate offline download stays within OpenTopoMap's 250 detailed tile rule. If OpenTopoMap objects or tightens its policy, turn off offline use of the cache at zoom 13+ (one check in `OfflineTileOverlay.localTile`).
- **Map source alternatives considered:**

| Source | Coverage | Offline | Cost | Verdict |
|---|---|---|---|---|
| OpenTopoMap (chosen) | World | 250 detailed tiles per area | Free | Chosen: worldwide topo, no account |
| Kartverket topo | Norway only | Open WMTS, bulk rules unconfirmed | Free | Rejected by the owner: limits the app to Norway |
| Paid topo tiles (for example MapTiler, Thunderforest Outdoors) | World | Larger offline regions allowed by plan | API key, per-request cost | Revisit if 6 × 6 km offline areas are too small |
| User-supplied MBTiles | Whatever the user brings | Unlimited | Free | Possible later add-on for power users |

  Risk: OpenTopoMap is a free community server with no uptime promise. Mitigations: downloaded areas and the cache keep working when it is down, and the source is one URL in `OfflineTileOverlay` and `TileDownloader`.
- **Attribution:** "© OpenStreetMap contributors, SRTM | map style © OpenTopoMap (CC-BY-SA)" shown at the bottom of the map panel (clear of Apple's Maps / Legal mark) and on the About screen.
- **Area selection UI:** the user pans the map to the desired view and taps "Download this view"; the visible `MKCoordinateRegion` becomes the bounds. Name defaults to a reverse-geocoded place name if online, otherwise "Area <date>".

## 10. UI

- **MapScreen:** `MapView` wrapper; long-press (`UILongPressGestureRecognizer`, 0.5 s) places `TargetAnnotation`; a bottom panel shows "Target: 1.4 km, bearing 042°", buttons "Start Guidance", "Clear Target", "Offline maps", "Settings". User-location dot shown. The Target is also drawn with a straight line to the current position.
- **Last map area (R1.1):** the visible region is kept in memory at the end of each pan and written to `map-region.json` only when the app goes to the background (no writes while panning or navigating). The map opens there; on the first launch it opens on a default region, and the first position fix still centres on the user.
- **GuidanceScreen:** black background, white/yellow text, a large arrow rotated by the course error, the status line, distance, bearing and GPS accuracy (no battery, R7.4); buttons **Say direction** (≥ 70 pt tall) and **Stop** (full-width, ≥ 90 pt tall). The arrow, status and distance sizes are `@ScaledMetric` values (140, 34 and 44 pt at the default size), so they grow and shrink with Dynamic Type; the rest uses text styles. A yellow label shows the scripted moment during simulation. The screen stays awake only while visible. The arrow has a VoiceOver label. No animations that need attention.
- **SettingsScreen:** controls for every item in R8.2 and R6.4, plus Test sounds.
- **First launch:** `SafetyNoticeView` sheet with "I understand" button; the acceptance is persisted (R7.5). It says the app is a supplement, not a replacement for a map, compass, training or avalanche safety equipment, and, in bold, that it follows a straight-line compass course with no knowledge of the terrain in between (cliffs, sudden drops, cornices, avalanche terrain). The About screen repeats the terrain warning.
- **Accessibility:** all controls ≥ 60×60 pt (R9.3), colour contrast ≥ 7:1 on the guidance screen.

## 10a. Language (R11)

- Core `Language` (english, norwegian) and `LanguageChoice` (system, english, norwegian). `LanguageChoice.resolved(preferred:)` maps the phone's first preferred language: `nb`, `nn` or `no` → Norwegian, anything else → English.
- All words live next to each other as English/Norwegian pairs, picked with `Language.t(en, nb)`. Screens call `env.t(...)`; speech text comes from `SpeechText` (core, unit-tested) and `GuidanceEngine.describe(_:target:language:)`. This works at runtime without restarting, unlike `.strings` files, which follow only the phone's language.
- The engine emits language-neutral cues for spoken items (`.distanceCall(Int)`, `.targetReached`); `SpeechText.spoken(_:style:error:language:)` turns any cue into words for the active language, or nil to play the tone.
- Speech uses the `nb-NO` voice for Norwegian and `en-GB` for English, falling back to English when a voice is missing.
- Numbers use the language's locale (`Language.formatDistance`, "1,4 km").
- iOS shows the location permission prompts itself, so they come from `App/Resources/{en,nb}.lproj/InfoPlist.strings` and follow the phone's language; `CFBundleLocalizations` is `[en, nb]`.
- The old `speechLanguage` settings key is read once: "en…" → English, otherwise System.

## 11. Persistence (`Persistence.swift`)

`JSONStore<T: Codable>` writes atomically (`.atomic`) to Application Support: `target.json`, `settings.json`, `areas.json`, `flags.json` (safety notice accepted). Loading errors fall back to defaults and are logged with `os.Logger`. Nothing is sent over the network except tile downloads (R10.1); no analytics SDKs.

## 12. Error handling

| Situation | Behaviour |
|---|---|
| Location denied | Explanation screen, no guidance (R10.3) |
| GPS fix lost > 15 s | `signalLost` cue; resumes automatically |
| Compass unreliable & slow | `directionUnreliable` cue, no left/right cues |
| Audio engine fails to start | Retry once; fall back to speech; show an alert when screen is visible |
| Tile download fails | Per-tile retry (3 tries); a non-image body counts as a failure; the area is marked "incomplete", does not count as covered (the target still shows "no offline map"), and has a Retry button that finishes it under the same record, skipping tiles already saved |
| Disk full | Download stops with message; partial area kept and flagged |
| App killed in background | Guidance ends; on next launch the Target persists, guidance does not auto-resume |

## 13. Testing strategy

- **Unit tests (XCTest/Swift Testing), no device needed:**
  - `Geo`: known city pairs for distance/bearing; error wrap-around cases (heading 350°, bearing 10° → +20°; heading 10°, bearing 350° → −20°).
  - `GuidanceEngine`: scripted sample sequences covering each acceptance criterion in R4–R7: urgency steps, hysteresis, back-on-course once, tick spacing, turn-around, signal loss at 15 s, restore, low accuracy throttle, arrival, distance buckets, compass fallback, unreliable compass.
  - `TileMath`: tile indices for known coordinates, counts for bounds.
  - `AudioCueEngine`: buffer synthesis lengths/frequencies via zero-crossing count; pan values for left/right.
  - `Persistence`: round-trip and corrupt-file fallback.
- **Simulation:** a `SampleReplay` tool feeding a recorded or synthetic GPX track into the engine, used in a debug "Simulate" mode (Xcode scheme location simulation also works).
- **UI tests (XCUITest, `UITests/`):** the app is launched with `-uiTesting` (fresh data folder, safety notice accepted, tile network and downloads stubbed offline), optionally `-seedAreas` and `-seedTarget`. Screens carry accessibility identifiers. Covered: long-press set, move and clear; locate button with the permission prompt; area list sizes, Retry and swipe delete; the guidance screen during a simulated trip and Stop; switching language at once.
- **On-device checks (manual):** background run with screen locked for 1 hour (battery ≤ 10%), headphones in/out, Bluetooth mono routes, cold-weather glove tapping, audible over wind test, airplane-mode offline map use.
- **Traceability:** each test file header lists the requirement IDs it covers.

## 14. Project setup

- One set of core sources, two build definitions: `Packages/WhiteoutCore/Package.swift` (fast `swift test` on the Mac) and the `WhiteoutCore` framework target in `project.yml` (the app). Both point at `Packages/WhiteoutCore/Sources/WhiteoutCore`, so they cannot hold different code; after adding a core file, run `xcodegen generate` so the app target picks it up.

- Xcode project `WhiteoutNavigator.xcodeproj`, iOS deployment target 17.0, SwiftUI lifecycle, Swift Package for the `Core` module (`WhiteoutCore`) so that its tests run via `swift test` on macOS without a simulator.
- Info.plist keys: `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `UIBackgroundModes` = `location`, `audio`.
- No third-party dependencies.
