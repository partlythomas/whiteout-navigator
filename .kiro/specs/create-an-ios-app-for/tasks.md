# Tasks: Whiteout Navigator (iOS)

Tasks are ordered. Each one builds on the earlier ones and ends with something that compiles and passes its tests. Requirement IDs (R1–R10) refer to `requirements.md`; section numbers (§) refer to `design.md`.

## Phase A: Project setup

- [x] 1. Create the Swift package `WhiteoutCore` (`Package.swift`, `Sources/WhiteoutCore`, `Tests/WhiteoutCoreTests`) with no dependencies; confirm `swift test` runs on macOS. (§14)
- [x] 2. Create the Xcode project `WhiteoutNavigator.xcodeproj` (SwiftUI app, iOS 17.0, iPhone) that links `WhiteoutCore`. Add Info.plist keys `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, and `UIBackgroundModes` = `location`, `audio`. Create the folders App, Platform, Maps, UI. Confirm it builds for the simulator. (§3, §14; R3.3)
- [x] 3. Add a `.gitignore` for Xcode and Swift Package Manager build output, and a short `README.md` with build and test commands.

## Phase B: Guidance core (pure Swift, in `WhiteoutCore`)

- [x] 4. Implement `Geo.swift`: `Coordinate`, `distance` (haversine), `bearing`, `courseError` with wrap-around. Write `GeoTests` with known city pairs and the wrap-around cases (350°/10° → +20°, 10°/350° → −20°). (§5; R1.2, R4.1)
- [x] 5. Implement `CueModel.swift` (`Side`, `Urgency`, `Cue`) and `Settings.swift` (`GuidanceSettings` with defaults and range clamping: dead band 5–30°, radius 10–100 m, announce interval off/100/200/500 m). Write tests for defaults, clamping and Codable round-trip. (§4; R6.4, R8.2, R8.5)
- [x] 6. Implement `GuidanceEngine` signal handling: no fix, 15 s stale fix → `signalLost` once, first fix after → `signalRestored`, accuracy > 50 m → `lowAccuracy` at most once per 60 s. Tests with scripted samples. (§6 steps 1–2; R7.1–R7.3)
- [x] 7. Add arrival and distance announcements to `GuidanceEngine`: `arrived` plus `speak("Target reached")` inside the radius, distance bucket speech when crossing an interval, first sample sets the bucket silently. Tests for each interval setting and for the arrival radius. (§6 steps 3–4; R6.1–R6.4)
- [x] 8. Add heading selection to `GuidanceEngine`: GPS course at ≥ 0.5 m/s, compass when slower and accuracy ≤ 25°, otherwise `directionUnreliable` at most once per 30 s and no turn cues. Tests for speed threshold, compass fallback and the unreliable case. (§6 step 5; R4.1, R5.1, R5.2, R5.4)
- [x] 9. Add course-error cues to `GuidanceEngine`: left/right by sign, urgency small/medium/large with intervals 2.5/1.5/0.8 s, turn-around above 150° every 3 s, dead-band hysteresis (2°), `backOnCourse` once, `onCourseTick` at most every 10 s, input smoothing on the heading vector. Tests covering every boundary (10°, 30°, 60°, 150°) and flapping at the dead-band edge. (§6 steps 6–7; R4.2–R4.7)
- [x] 10. Add `describe(...)` for "Say direction", returning text such as "Turn left, 20 degrees, 340 metres" or "On course, 340 metres", independent of cooldowns. Tests for left, right, on-course and unreliable cases. (§6; R5.3)
- [x] 11. Add `SampleReplay` (feeds a list of samples, or a GPX track, to the engine and returns the cues with timestamps). Write an end-to-end test: a simulated 2 km ski track with a drift and a correction ends in `arrived`. (§13)

## Phase C: Storage

- [x] 12. Implement `Persistence.swift` (`JSONStore<T: Codable>`, atomic writes into Application Support, default fallback and `os.Logger` log on a corrupt file). Store `Target`, `GuidanceSettings` and flags (safety notice accepted). Tests for round-trip and corrupt-file fallback. (§11; R1.6, R7.5, R8.5)

## Phase D: Audio

- [x] 13. Implement tone synthesis in `AudioCueEngine`: build `AVAudioPCMBuffer`s for every row of the cue table (§7) with 5 ms attack/release, including sweeps and the click after right cues. Tests count zero crossings to check frequencies and check buffer durations. (R4.2–R4.8)
- [x] 14. Implement playback in `AudioCueEngine`: `AVAudioEngine` with a player node and mixer, pan −1/0/+1 per cue, volume from settings, engine stops when idle for more than 5 s and restarts before the next cue. Add `AVAudioSession` setup (`.playback`, duck others, notify others on deactivate). Tests check the pan values; verify sound manually in the simulator. (§7; R4.2, R4.3, R8.1)
- [x] 15. Implement mono-route detection and the pitch-glide fallback (left falls, right rises, same rhythms). Observe `routeChangeNotification`. (§7; R4.9)
- [x] 16. Implement `CueScheduler`: one slot, priority safety > speech > turn > tick, oldest first; only stale (> 2 s) turn and tick tones are dropped, never safety cues or speech. Unit tests for priority, arrival order and dropping. (§7)
- [x] 17. Implement `SpeechAnnouncer` (`AVSpeechSynthesizer`, voice for the chosen language; when that voice is missing, speech switches to the English phrases) and the speech cue style: every cue except the on-course tick and the arrival tone is spoken, "Left 30" / "Right 45" rounded to 5°. Handle audio interruptions and restart the tone engine after speech or an interruption. (§7; R8.2, R8.3, R11.3)
- [x] 18. Build the `TestSoundsScreen` that plays every cue on demand. (R8.4)

## Phase E: Location, background and device inputs

- [x] 19. Implement `LocationService`: `CLLocationManager` with best accuracy, no distance filter, background updates on, no automatic pausing, heading updates with filter 5°, suppressed calibration prompt; expose an `AsyncStream<Sample>` merging the latest location and heading. (§8; R3.3, R5.2)
- [x] 20. Add the 1-second watchdog task that emits a no-new-fix sample so signal loss is detected without updates. (§8; R7.1)
- [x] 21. Implement the permission flow: ask When In Use, then Always, on the first guidance start; show an explanation screen with a button to Settings when denied. (§8; R10.2, R10.3)
- [x] 22. ~~Battery warnings~~ Removed: the app neither speaks nor shows the battery level. (R7.4)
- [x] 23. ~~Headset controls~~ Removed: they needed a silent audio stream all trip to receive presses, and battery comes first. Stop and Say direction are on-screen buttons. (§8; R3.5, R5.3)
- [x] 24. Implement the `GuidanceController` (`@MainActor`) that connects `LocationService` → `GuidanceEngine` → `CueScheduler`/`SpeechAnnouncer`; start plays `guidanceStarted`, stop plays `guidanceStopped`, arrival ends guidance automatically. Add a debug Simulate mode that uses `SampleReplay`. (§1, §6; R3.1, R3.2, R3.5, R6.3)
- [x] 24a. Add the optional standing-still signal: `stillSignalEnabled` and `stillSignalSeconds` settings (old settings files still load), engine cue `standingStill`, its tone, a settings toggle with interval picker, and a Test sounds entry. (§4, §6, §7; R5.5, R8.5)

## Phase F: Offline maps

- [x] 25. Implement `TileMath` (lat/lon ↔ tile index, tile ranges per zoom for bounds, tile count, size estimate at 20 KB per tile, OpenTopoMap limit of 250 detailed tiles at zoom 13+). Tests with known tile indices. (§9; R2.1, R2.2)
- [x] 26. Implement `OfflineTileStore` (path scheme `Tiles/<z>/<x>/<y>.png`, `areas.json`, area records, reference-counted delete that keeps tiles used by other areas). Tests with a temporary directory. (§9; R2.4)
- [x] 27. Implement `TileDownloader` (actor, 100 ms spacing, User-Agent, skip existing tiles and count their size, 3 retries with backoff, PNG/JPEG only, progress closure, cancel, resume and retry under the same area id, stop if the area is deleted meanwhile). Tests use an injected fetch closure. (§9; R2.1, R2.2, R2.7)
- [x] 28. Implement `OfflineTileOverlay` (`MKTileOverlay` subclass: downloaded areas → browse cache → OpenTopoMap over the network, saved to the cache; offline, a coarser saved tile enlarged; nothing saved → blank; zoom 3–17; replaces Apple's map). App tests cover each path with an injected fetch. (§9; R1.4, R2.3, R2.6)

## Phase G: User interface

- [x] 29. Build `MapView` (`UIViewRepresentable` over `MKMapView`) with the offline overlay, user location, long-press to place or move the Target, Target annotation and a line to the current position, and attribution label. (§9, §10; R1.1–R1.4)
- [x] 30. Build `MapScreen`: bottom panel with distance and bearing to the Target, "Start Guidance", "Clear Target", links to Offline maps and Settings; banner when no area is downloaded; warning for a Target outside downloaded areas while offline; persist and restore the Target. (§10; R1.2, R1.3, R1.5, R1.6, R2.5)
- [x] 30a. Add the locate button (follow, follow with heading, off) and ask When In Use on its first tap. (§8, §10; R1.7, R10.2)
- [x] 31. Build `OfflineAreasScreen`: "Download this view" with size estimate and the 250 detailed tile limit message, progress with cancel, list of areas with size and delete. (§9, §10; R2.1, R2.2, R2.4)
- [x] 31a. Show OpenTopoMap at all times: online tiles with a browse cache, enlarged coarser tiles offline, never Apple's map; cap downloads at OpenTopoMap's 250 detailed tiles; move the map credit into the panel. (§9; R1.4, R2.1, R2.3, R2.6)
- [x] 32. Build `GuidanceScreen`: black high-contrast layout, large rotating arrow, distance, bearing, accuracy, Stop (≥ 80 pt) and Say direction (≥ 60 pt) buttons, idle timer disabled only while visible, Dynamic Type and VoiceOver labels. (§10; R3.4, R3.6, R9.3)
- [x] 33. Build `SettingsScreen` for dead band, arrival radius, announce interval, cue style, volume and speech language, bound to `GuidanceSettings` and saved on change; link to Test sounds. (§10; R6.4, R8.2, R8.5)
- [x] 34. Build `SafetyNoticeView` shown on first launch until accepted, and an About screen with the map attribution text. (§9, §10; R7.5)
- [x] 34a. Add Norwegian: Language setting (System default, English, Norsk), all screen text and speech in both languages, Norwegian voice, locale number formatting, Norwegian permission prompts, migration of the old speech language setting. (§10a; R8.2, R11)

## Phase H: Integration and verification

- [ ] 35. Wire everything in `AppEnvironment` and the app entry point; confirm the full flow in the simulator with a GPX route: set Target, start guidance, hear cues, arrive, guidance ends. (§1; R1–R6)
- [x] 36b. Fix the third PR #1 review: arrival accepts accuracy up to max(radius, 30 m) and says "Nearly there" at 2 × radius; Precise Location off is detected and explained; English phrases when no Norwegian voice is installed; no area deletion or resurrection during a download; GuidanceController driven through protocols with fake-based tests; guidance screen text scales with Dynamic Type; stale spec text corrected. (§6, §8, §9, §10; R2.7, R6.2, R6.5, R10.4, R11.3)
- [x] 36a. Fix the PR #1 review findings: no stale fix re-sent on compass updates, safety cues beat speech and are never dropped, arrival needs two accurate fixes, repeated "signal lost", image-only tiles and a bounded browse cache, fast offline tile fallback, no double start, passive location after a trip, render-path disk reads removed, docs and privacy text corrected, tile source decision recorded. (§7, §8, §9, §14; R6.2, R7.1, R10.1)
- [x] 36. Add a requirement-traceability header to each test file and run all unit tests (`swift test` for the core, Xcode tests for the rest). Fix failures. (§13)
- [ ] 37. Run the manual device checklist and record results in `docs/device-test-results.md`: 1-hour locked-screen run (battery ≤ 10%/h), headphones in and out, Bluetooth mono route, glove tapping, audible over wind, airplane-mode offline map use. (§13; R3.3, R4.8, R9.1)
- [x] 38. Final review against `requirements.md`: tick off every acceptance criterion with the test or manual check that proves it; list any gaps as follow-up issues. Done in `docs/requirements-review.md` (63 criteria: 39 proven, 20 partly, 4 gaps); follow-ups are issues #2–#7.
- [x] 38a. Fix the review follow-ups: remember the last map area (#2), detect all mono outputs (#3), tests for start/stop cues, spoken-turn spacing and download cancel (#4), XCUITest target for the screens (#5), drop the contradicting Test sounds sentence from R8.3 (#7). #6 is the device checklist (task 37). (§7, §10, §13; R1.1, R2.2, R3.2, R3.5, R4.9, R8.3)
