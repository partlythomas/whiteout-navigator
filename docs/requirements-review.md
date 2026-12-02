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
| 1 | Test: `FollowUpIssueTests.mapRegionIsSavedAndRestored`, `mapRegionClampsBadValues`. Code: the visible area is saved when the app goes to the background and the map opens there; the first fix still centres on the user. (Fixed in [#2](https://github.com/partlythomas/whiteout-navigator/issues/2).) | ✅ |
| 2 | UI test: `testLongPressSetsMovesAndClearsTheTarget`. Distance and bearing need a position, so the test sees the coordinate form. | ✅ |
| 3 | UI test: `testLongPressSetsMovesAndClearsTheTarget`. | ✅ |
| 4 | Test: `OfflineOverlayTests.testSettings` (`canReplaceMapContent`), `testOfflineWithNothingFailsAndStaysBlank`. Sim: screenshot shows only OpenTopoMap. | ✅ |
| 5 | Code: Clear Target is only on the map screen; during navigation the full-screen guidance view covers it, so no cues can be playing. | ✅ |
| 6 | Test: `EnvironmentTests.testTargetAndSettingsPersist`, `PersistenceTests.roundTripAll`. | ✅ |
| 7 | UI test: `testLocateButtonStartsFollowing` (permission, then follow). Follow with heading needs a compass: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |

## R2. Offline topographic maps

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `TileMathTests.sizeAndLimit`, `limitCountsOnlyDetailTiles`, `DownloaderTests.rejectsHugeAreas`, `downloadsAllAndResumes`. | ✅ |
| 2 | Test: `FollowUpIssueTests.cancelStopsTheDownloadAndRemovesTheArea`. Progress and size estimate: code. | ✅ |
| 3 | Test: `testDownloadedAreaWinsWithoutNetwork`, `testOfflineEnlargesCoarserTile`. Setting a Target offline: code only. | ✅ |
| 4 | Test: `deleteKeepsSharedTiles`, `saveOnlyIfPresentNeverResurrects`. UI test: `testAreaListShowsSizesRetryAndDelete` (sizes, swipe delete). | ✅ |
| 5 | Test: `TileStoreTests.coverage`, `incompleteAreaIsNotCovered`. Warning text in `MapScreen` (shown online too, which is stricter than required). | ✅ |
| 6 | Test: `testNetworkTileIsCachedForOfflineUse`, `testNonImageBodyIsNeverCached`, `testOfflineEnlargesCoarserTile`, `pruneRemovesOldAndExtraTiles`. | ✅ |
| 7 | Test: `failedTilesMarkIncomplete`, `incompleteAreaIsNotCovered`, `downloadsAllAndResumes` (same id, only missing tiles), `captivePortalPageMarksTileFailed`, `deletingAnAreaWhileItDownloadsDoesNotBringItBack`. UI test: Retry shown only on the unfinished area. | ✅ |

## R3. Start and stop navigation

| # | Evidence | Verdict |
|---|---|---|
| 1 | Test: `GuidanceControllerTests.testDoubleStartDuringPermissionPromptRunsOnce` (one location stream). Real location and heading updates: device. | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 2 | Test: `testStartPlaysTheStartedCue`, `testStartedCueIsSpokenInSpeechStyle`. | ✅ |
| 3 | Code: `UIBackgroundModes` location + audio, background location updates on. | ❌ device only, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 4 | Code: no modal during navigation; idle timer only while visible. | ❌ device only, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |
| 5 | Test: `testStopPlaysTheStoppedCueAndStopsLocation`. UI test: Stop returns to the map (`testGuidanceScreenShowsAndStops`). | ✅ |
| 6 | UI test: `testGuidanceScreenShowsAndStops` (status, distance, Say direction, Stop). | ✅ |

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
| 9 | Test: `monoGlideDirection`, `FollowUpIssueTests.monoDetection` (hands-free, or every output reporting one channel). Real routes: device. (Fixed in [#3](https://github.com/partlythomas/whiteout-navigator/issues/3).) | 🟡 [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) |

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
| 3 | Test: `spokenFollowsStyle`, `everyCueExceptTickAndArrivalIsSpoken`, `turnsIncludeRoundedDegrees`, `testSpokenTurnsAreAtLeastThreeSecondsApart`. The contradicting Test sounds sentence was removed (fixed in [#7](https://github.com/partlythomas/whiteout-navigator/issues/7)). | ✅ |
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
| 4 | UI test: `testLanguageSwitchesAtOnce` (Settings switches to Norwegian at once). | ✅ |
| 5 | Test: `distanceFormatting`. | ✅ |
| 6 | Built app contains `en.lproj` and `nb.lproj`, `CFBundleLocalizations` = en, nb, and the precise-location purpose text. | ✅ |
| 7 | Test: `oldSpeechLanguageKeyMigrates`. | ✅ |

## Summary

All 63 acceptance criteria were reviewed. Updated after the follow-up issues #2, #3, #4, #5 and #7 were fixed on the same branch.

- ✅ 50 are proven by tests, UI tests, the simulator or direct code checks.
- 🟡 10 are implemented and tested as far as a simulator allows; the rest needs the device checklist.
- ❌ 3 can only be proven on a device: R3.3, R3.4 and R9.1.

Every 🟡 and ❌ that remains is part of the device checklist, [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) (task 37).

Evidence kinds now also include **UI test**: XCUITest in `UITests/` (5 tests). The app runs with `-uiTesting`, which uses a fresh data folder, accepts the safety notice and turns the tile network off, so the tests need neither GPS nor the internet.

## Follow-up issues

| Issue | Covers | Status |
|---|---|---|
| [#2](https://github.com/partlythomas/whiteout-navigator/issues/2) Remember the last map area | R1.1 | Fixed |
| [#3](https://github.com/partlythomas/whiteout-navigator/issues/3) Detect all mono audio outputs | R4.9 | Fixed (real routes in #6) |
| [#4](https://github.com/partlythomas/whiteout-navigator/issues/4) Tests for start/stop cues, spoken-turn spacing and download cancel | R2.2, R3.2, R3.5, R8.3 | Fixed |
| [#5](https://github.com/partlythomas/whiteout-navigator/issues/5) UI tests for the map, areas, guidance and settings screens | R1.2, R1.3, R1.7, R2.4, R2.7, R3.6, R11.4 | Fixed |
| [#6](https://github.com/partlythomas/whiteout-navigator/issues/6) Run the device checklist (task 37) | R1.7, R3.1, R3.3, R3.4, R4.1, R4.8, R4.9, R5.2, R8.1, R9.1–R9.3, R10.4 | Open: needs an iPhone outdoors |
| [#7](https://github.com/partlythomas/whiteout-navigator/issues/7) Fix the R8.3 / R8.4 contradiction | R8.3 | Fixed |

Task 35 (a full simulator run against a GPX route) is still open and is tracked in `tasks.md`.
