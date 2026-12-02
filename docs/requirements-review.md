# Requirements review (task 38)

Review of every acceptance criterion in `.kiro/specs/create-an-ios-app-for/requirements.md` against the code on branch `feat/guidance-core` (PR #1), 2 December 2026.

Evidence kinds:

- **Test**: an automated test that checks the behaviour. Core tests are Swift Testing (`Packages/WhiteoutCore/Tests`, 95 tests); app tests are XCTest (`AppTests`, 13 tests). Both pass locally and in CI.
- **Code**: checked by reading the code; no automated test.
- **Sim**: seen in the iOS simulator.
- **Device**: can only be proven on an iPhone outdoors (task 37).

Verdicts: ✅ proven, 🟡 implemented but only partly proven, ❌ gap. Gaps link to a follow-up issue.

## R1. Choose a Target on a topographic map

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: `MapView` centres on the first user location. Without a fix it opens on a fixed region (61.5° N, 8.5° E), not the last map area. | ❌ [#2](https://github.com/partlythomas/whiteout-navigator/issues/2) |
| 2 | Code: long-press sets `env.target`; panel shows distance and bearing (`MapScreen.targetSummary`). Sim: long-press used in manual runs. | 🟡 no UI test, [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |
| 3 | Code: a new long-press replaces `env.target`. Sim. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |
| 4 | Test: `OfflineOverlayTests.testSettings` (`canReplaceMapContent`), `testOfflineWithNothingFailsAndStaysBlank`. Sim: screenshot shows only OpenTopoMap. | ✅ |
| 5 | Code: Clear Target is only on the map screen; during navigation the full-screen guidance view covers it, so no cues can be playing. | ✅ |
| 6 | Test: `EnvironmentTests.testTargetAndSettingsPersist`, `PersistenceTests.roundTripAll`. | ✅ |
| 7 | Code: locate button cycles `.follow` → `.followWithHeading` → `.none`; MapKit's mode-change callback resets it on pan. Not run in the simulator. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |

## R2. Offline topographic maps

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `TileMathTests.sizeAndLimit`, `limitCountsOnlyDetailTiles`, `DownloaderTests.rejectsHugeAreas`, `downloadsAllAndResumes`. | ✅ |
| 2 | Code: progress, size estimate and Cancel in `OfflineAreasScreen`. No test for `TileDownloader.cancel()`. | 🟡 [#4](https://github.com/partlythomas/whiteout-navigator/issues/4) |
| 3 | Test: `testDownloadedAreaWinsWithoutNetwork`, `testOfflineEnlargesCoarserTile`. Setting a Target offline: code only. | ✅ |
| 4 | Test: `TileStoreTests.deleteKeepsSharedTiles`, `saveOnlyIfPresentNeverResurrects`. List and swipe-delete: code. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |
| 5 | Test: `TileStoreTests.coverage`, `incompleteAreaIsNotCovered`. Warning text in `MapScreen` (shown online too, which is stricter than required). | ✅ |
| 6 | Test: `testNetworkTileIsCachedForOfflineUse`, `testNonImageBodyIsNeverCached`, `testOfflineEnlargesCoarserTile`, `pruneRemovesOldAndExtraTiles`. | ✅ |
| 7 | Test: `failedTilesMarkIncomplete`, `incompleteAreaIsNotCovered`, `downloadsAllAndResumes` (same id, only missing tiles), `captivePortalPageMarksTileFailed`, `deletingAnAreaWhileItDownloadsDoesNotBringItBack`. Retry button: code, not tapped. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |

## R3. Start and stop navigation

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `GuidanceControllerTests.testDoubleStartDuringPermissionPromptRunsOnce` (one location stream). Real location and heading updates: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 2 | Code: `start` submits `.guidanceStarted`; its tone and phrase exist (`everyToneCueHasASpec`). No test asserts it is played. | 🟡 [#4](https://github.com/partlythomas/whiteout-navigator/issues/4) |
| 3 | Code: `UIBackgroundModes` location + audio, background location updates on. | ❌ device only, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 4 | Code: no modal during navigation; idle timer only while visible. | ❌ device only, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 5 | Test: `testArrivalEndsNavigationAfterTheDelay` (location stopped). The "navigation stopped" cue is played in code; no test asserts it. | 🟡 [#4](https://github.com/partlythomas/whiteout-navigator/issues/4) |
| 6 | Code: `GuidanceScreen` shows arrow, status, distance, bearing, accuracy, Stop. Sim: seen during simulation. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |

## R4. Course-correction sound signals

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: the engine runs on every location and heading update (GPS about 1 Hz). | 🟡 device rate check, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 2 | Test: `CourseCueTests.sideFollowsSign`, `ToneTests.panAndRhythmDiffer` (pan −1). | ✅ |
| 3 | Test: same (pan +1). | ✅ |
| 4 | Test: `boundaries`, `repeatIntervals`, `ToneTests.urgencySteps`. | ✅ |
| 5 | Test: `backOnCourseOnceAndTickSpacing`, `hysteresisStopsFlapping`. | ✅ |
| 6 | Test: `backOnCourseOnceAndTickSpacing`. | ✅ |
| 7 | Test: `boundaries` (±151°), `SimulationScenarioTests.everyPhaseHasItsCue`. | ✅ |
| 8 | Test: `panAndRhythmDiffer`. Audible over wind: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 9 | Test: `monoGlideDirection`. Code: mono route detected only for Bluetooth hands-free (HFP). | 🟡 [#3](https://github.com/partlythomas/whiteout-navigator/issues/3) |

## R5. Direction source

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `usesGPSCourseWhenMoving`, `speedThresholdIsInclusive`. | ✅ |
| 2 | Test: `usesCompassWhenSlow`. Code: `trueHeading`, portrait orientation. Real compass: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 3 | Test: `DescribeTests.leftRightOnCourse`, `unreliableAndNoFix`, `testSpeechFallsBackToEnglishWithoutNorwegianVoice`. | ✅ |
| 4 | Test: `unreliableCompassThrottled`, `invalidCompassAccuracyIsUnreliable`. | ✅ |
| 5 | Test: `StillSignalTests` (off by default, every interval, reset only when leaving the circle, jitter and speed spikes, no compass, interval choices). | ✅ |

## R6. Arrival and progress

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `announcesWhenCrossingInterval`, `hundredMetreInterval`, `announcementOff`; Say direction includes distance (`leftRightOnCourse`). | ✅ |
| 2 | Test: `arrivesAfterTwoAccurateFixesInsideRadius`, `oneJumpyFixDoesNotArrive`, `arrivesWith30mAccuracyAnd25mRadius`, `largeRadiusUsesItsOwnAccuracyLimit`, `compassUpdatesOfTheSameFixDoNotArrive`, `safetyBeatsSpeechSoArrivalToneComesFirst`. | ✅ |
| 3 | Test: `arrivesAfterTwoAccurateFixesInsideRadius` (no cues after), `testArrivalEndsNavigationAfterTheDelay`, `testStopDuringArrivalDelayThenRestartIsNotStoppedByTheOldTimer`. | ✅ |
| 4 | Test: `SettingsTests.clamping`. Settings controls: code. | ✅ |
| 5 | Test: `nearTargetOnceThenReArmed`. | ✅ |

## R7. Signal quality and safety alerts

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `lostAfter15sThenRestored`, `signalLostRepeatsWhileLost`, `signalLostFiresWhileTheCompassKeepsUpdating`, `compassUpdatesDoNotResendAnOldFix`. | ✅ |
| 2 | Test: `lostAfter15sThenRestored`. | ✅ |
| 3 | Test: `lowAccuracyThrottled`. | ✅ |
| 4 | Code: no battery API is used anywhere in `App/`. | ✅ |
| 5 | Sim: notice shown on first launch in English and Norwegian. Test: flag persists (`testTargetAndSettingsPersist`). | ✅ |

## R8. Audio behaviour and settings

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: `.playback` with `.duckOthers`; route changes restart the engine. | 🟡 device, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 2 | Code: `SettingsScreen` has dead band 5–30°, volume, cue style, language. Test: `clamping`. | ✅ |
| 3 | Test: `spokenFollowsStyle`, `everyCueExceptTickAndArrivalIsSpoken`, `turnsIncludeRoundedDegrees`. The 3 s gap between spoken turns: code, no test. The criterion's last sentence ("Test sounds SHALL follow the selected style") contradicts R8.4, which has a fixed Tones list and a Speech list. | 🟡 [#4](https://github.com/partlythomas/whiteout-navigator/issues/4), [#7](https://github.com/partlythomas/whiteout-navigator/issues/7) |
| 4 | Test: `SpeechExampleTests.examplesCoverEveryPhrase`, `everyPhraseExistsInBothLanguages`. Screen: code. | ✅ |
| 5 | Test: `roundTripAll`, `oldSettingsFileStillLoads`, `roundTripKeepsAnnounceOff`, `testTargetAndSettingsPersist`. | ✅ |

## R9. Battery and cold-weather operation

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: engine stops when idle, no keep-alive audio, no map work with the screen off. Measurement: device. | ❌ device only, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 2 | Code: the map is not drawn with the screen off, so no tile requests; only location and audio run. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 3 | Code: Say direction 70 pt, Stop 90 pt tall, full width; Stop is one tap. Gloves: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |

## R10. Privacy

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: the only network calls are tile requests (`OfflineTileOverlay`, `TileDownloader`); About says the tile server sees the area. | ✅ |
| 2 | Code: permission is only requested from `requestForLocate()` (locate tap) and `ensureAuthorized()` (Start); "Always" only in `ensureAuthorized()`. Texts in `InfoPlist.strings`. | ✅ |
| 3 | Test: `testDeniedAndReducedAccuracyDoNotStart`. Screen: `PermissionDeniedView`. | ✅ |
| 4 | Test: `testDeniedAndReducedAccuracyDoNotStart`. The temporary full accuracy prompt: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |

## R11. Language

| # | Evidence | Verdict |
|---|---|---|
| 1 | Code: Language picker with System, English, Norsk. Test: default `.system` (`oldSpeechLanguageKeyMigrates`). | ✅ |
| 2 | Test: `systemChoiceFollowsPhone`. Sim: Norwegian phone language showed the Norwegian first-run screen. | ✅ |
| 3 | Test: `norwegianPhrases`, `everyPhraseExistsInBothLanguages`, `speechFallsBackToEnglishWithoutANorwegianVoice`, `testSpeechFallsBackToEnglishWithoutNorwegianVoice`. Settings note: code. | ✅ |
| 4 | Code: every text and phrase is chosen at render or speak time from the current setting. Not checked in the simulator. | 🟡 [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) |
| 5 | Test: `distanceFormatting`. | ✅ |
| 6 | Built app contains `en.lproj` and `nb.lproj`, `CFBundleLocalizations` = en, nb, and the precise-location purpose text. | ✅ |
| 7 | Test: `oldSpeechLanguageKeyMigrates`. | ✅ |

## Summary

All 63 acceptance criteria were reviewed.

- ✅ 39 are proven by tests, the simulator or direct code checks.
- 🟡 20 are implemented but need a UI test, a missing unit test or a device check.
- ❌ 4 are gaps: one feature gap (R1.1) and three that can only be proven on a device (R3.3, R3.4, R9.1).

## Follow-up issues

| Issue | Covers |
|---|---|
| [#2](https://github.com/partlythomas/whiteout-navigator/issues/2) Remember the last map area | R1.1 |
| [#3](https://github.com/partlythomas/whiteout-navigator/issues/3) Detect all mono audio outputs | R4.9 |
| [#4](https://github.com/partlythomas/whiteout-navigator/issues/4) Add tests for start/stop cues, spoken-turn spacing and download cancel | R2.2, R3.2, R3.5, R8.3 |
| [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) Add UI tests for the map, areas, guidance and settings screens | R1.2, R1.3, R1.7, R2.4, R2.7, R3.6, R11.4 |
| [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) Run the device checklist (task 37) | R3.1, R3.3, R3.4, R4.1, R4.8, R5.2, R8.1, R9.1–R9.3, R10.4 |
| [#7](https://github.com/partlythomas/whiteout-navigator/issues/7) Fix the R8.3 / R8.4 contradiction about Test sounds | R8.3 |

Task 35 (a full simulator run against a GPX route) is still open and is tracked in `tasks.md`.
