# Requirements: Whiteout Navigator (iOS)

## Introduction

Whiteout Navigator is an iOS app for skiers who must travel in a whiteout (no visibility from snow or fog). The skier picks a target point on a topographic map before or during the trip. While skiing, the app compares the skier's heading with the direction to the target and plays sound signals that tell the skier how to correct course. The skier never has to take out the phone or look at the map again.

Scope assumptions (see Decisions in chat):
- iPhone only, iOS 17+, Swift/SwiftUI.
- Positioning uses GPS (Core Location). Direction uses the direction of travel (GPS course) while moving, and the compass (heading) as a fallback when slow.
- Topographic maps are downloaded for offline use before the trip. No network is assumed in the field.
- Audio plays through headphones/earbuds or the phone speaker. The phone stays in a pocket or chest strap.

## Glossary

- **Target**: the point the skier chose on the map.
- **Course error**: signed angle between the skier's direction of travel and the bearing to the Target (negative = Target is to the left, positive = to the right).
- **Dead band**: the course error range (default ±10°) treated as "on course".
- **Cue**: a sound signal played to communicate course state.

## Requirements

### R1. Choose a Target on a topographic map

**User story:** As a skier, I want to set a point on a topographic map, so that the app knows where I am going.

Acceptance criteria:
1. WHEN the app opens, THE app SHALL show a topographic map centred on the skier's current position (or the last known map area if no position fix exists).
2. WHEN the user long-presses a location on the map, THE app SHALL place a Target marker there and show its distance and compass bearing from the current position.
3. WHEN the user long-presses a different location, THE app SHALL move the Target to the new location.
4. THE app SHALL show only the OpenTopoMap topographic map, with contour lines and elevation labels; Apple's map SHALL NOT be shown. Where no topographic tile is available (offline and not saved), the map SHALL stay blank.
5. WHEN the user taps "Clear Target", THE app SHALL remove the Target and stop all Cues.
6. THE app SHALL keep the Target after the app is closed and reopened.
7. WHEN the user taps the locate button, THE app SHALL centre the map on the current position and follow it; a second tap SHALL also turn the map with the skier's heading, and a third tap SHALL stop following. Panning the map SHALL stop following.

### R2. Offline topographic maps

**User story:** As a skier, I want maps to work without mobile coverage, so that the app works in the mountains.

Acceptance criteria:
1. WHEN the user selects a rectangular area and taps "Download", THE app SHALL store the topographic tiles for that area on the device for zoom levels 10 through 15, within OpenTopoMap's limit of at most 250 tiles at zoom 13 or higher per area; larger areas SHALL be refused with a request to zoom in.
2. WHILE a download is running, THE app SHALL show progress and the estimated storage size, and SHALL allow cancelling.
3. WHEN the device has no network, THE app SHALL still display, pan and zoom downloaded areas and allow setting a Target in them.
4. WHEN the user opens the map area list, THE app SHALL list downloaded areas with size and SHALL allow deleting each one.
5. IF the user tries to set a Target outside any downloaded area while offline, THEN THE app SHALL still accept the Target (coordinates only) and SHALL warn that no map is available there.
6. WHEN the map is viewed online, THE app SHALL save the viewed tiles in a cache and SHALL use them later without network; offline, a missing tile SHALL be shown enlarged from a coarser saved tile when one exists.
7. IF a download does not finish (failed tiles, or the app was stopped), THEN THE area SHALL be shown as incomplete, SHALL NOT count as covering the Target (the "no offline map" warning stays), and SHALL offer a Retry action that finishes the same area, fetching only the missing tiles.

### R3. Start and stop guidance

**User story:** As a skier, I want to start guidance with one action and then pocket the phone, so that I can ski with my hands free.

Acceptance criteria:
1. WHEN a Target exists and the user taps "Start Guidance", THE app SHALL begin continuous location and heading updates and begin playing Cues.
2. WHEN guidance starts, THE app SHALL play a distinct "guidance started" Cue so the skier knows it is active without looking.
3. WHILE guidance is active, THE app SHALL keep working with the screen locked and the app in the background.
4. WHILE guidance is active, THE app SHALL prevent the screen from showing anything that needs interaction to continue; guidance SHALL NOT pause when the screen turns off.
5. WHEN the user taps "Stop Navigation", THE app SHALL stop Cues and location updates and play a "navigation stopped" Cue. Headset or remote buttons are not used: supporting them would need audio running all trip, which costs battery (see Out of Scope).
6. WHEN guidance is active and the user opens the app, THE app SHALL show a high-contrast screen with distance to Target, bearing, course error, and a large Stop button.

### R4. Course-correction sound signals

**User story:** As a skier, I want to hear whether to turn left or right, so that I stay on course without looking.

Acceptance criteria:
1. WHILE guidance is active and the skier is moving faster than 0.5 m/s, THE app SHALL compute the course error at least once per second.
2. WHEN the absolute course error exceeds the Dead band and the Target is to the left, THE app SHALL play a left-turn Cue, panned to the left stereo channel.
3. WHEN the absolute course error exceeds the Dead band and the Target is to the right, THE app SHALL play a right-turn Cue, panned to the right stereo channel.
4. THE app SHALL make the Cue more urgent (higher repetition rate and higher pitch) as the absolute course error grows, in at least three distinct steps: small (10°–30°), medium (30°–60°), large (over 60°).
5. WHEN the skier moves from outside the Dead band back inside it, THE app SHALL play a short "back on course" Cue once.
6. WHILE the course error is inside the Dead band, THE app SHALL play only a quiet periodic "on course" tick, at most once every 4 seconds, so that silence does not look like a failure.
7. WHEN the course error is over 150° (skier heading away from the Target), THE app SHALL play a distinct "turn around" Cue.
8. THE Cue patterns SHALL be distinguishable without sight: left and right differ in stereo position AND in rhythm, and the user SHALL be able to hear them over wind when using the phone speaker at full volume or earbuds at normal volume.
9. IF only one audio channel is available (mono output), THEN THE app SHALL use a rising pitch pattern for right and a falling pitch pattern for left.

### R5. Direction source when moving slowly or standing still

**User story:** As a skier, I want a usable direction even when I move slowly or stop, so that I can still orient myself.

Acceptance criteria:
1. WHILE the speed is at or above 0.5 m/s, THE app SHALL use the GPS course as the direction of travel.
2. WHILE the speed is below 0.5 m/s AND the app is on screen, THE app SHALL use the compass heading corrected to true north, and SHALL assume the phone's top edge points in the direction the skier faces. WHILE the speed is below 0.5 m/s and the app is not on screen (screen locked, phone in a pocket), THE app SHALL play no left/right or "direction unreliable" Cues. "Say direction" always uses the compass.
3. WHEN the user taps the "Say direction" control, THE app SHALL speak the course error and distance aloud, for example "Turn left, 20 degrees, 340 metres".
4. IF the compass accuracy is poor or uncalibrated while using it, THEN THE app SHALL play a "direction unreliable" Cue and SHALL NOT play left/right Cues based on the compass.
5. WHERE the "Signal when standing still" setting is on (default off), WHILE the skier stays within 10 m of one spot (widened to the GPS accuracy, at most 25 m) and the reported speed is below 0.8 m/s, THE app SHALL play a distinct "standing still" Cue once per stop, one configured interval (5, 10, 15, 30 or 60 s; default 15 s) after the skier stops. After it, WHILE the app is not on screen, turn and on-course Cues SHALL stay quiet until the skier leaves the circle; with the app on screen they keep playing. Only leaving that circle SHALL reset the timer, so GPS position jitter and short speed spikes SHALL NOT reset it. The Cue SHALL play even when the compass is unreliable.

### R6. Arrival and progress

**User story:** As a skier, I want to know when I reach the Target and how far I have left, so that I can stop at the right place.

Acceptance criteria:
1. WHILE guidance is active, THE app SHALL speak the remaining distance at every configured interval (default every 200 m) and when the skier asks via "Say direction".
2. WHEN two consecutive distinct GPS fixes are within the arrival radius of the Target (default 25 m), each with a horizontal accuracy no worse than the larger of the radius and 30 m, THE app SHALL play a distinct "arrived" Cue followed by the spoken "Target reached". A single fix, a compass update re-sending the same fix, or fixes less accurate than that SHALL NOT end navigation.
3. WHEN the Target is reached, THE app SHALL stop course Cues and end guidance automatically.
4. THE app SHALL let the user change the arrival radius (10–100 m) and the distance announcement interval (off, 100 m, 200 m, 500 m).
5. WHEN the skier first comes within twice the arrival radius, THE app SHALL speak "Nearly there" once; it SHALL say it again only after the skier has moved more than three radii away.

### R7. Signal quality and safety alerts

**User story:** As a skier, I want to be told when the app cannot be trusted, so that I do not follow bad guidance.

Acceptance criteria:
1. IF no GPS fix has been received for 15 seconds while guidance is active, THEN THE app SHALL play a "signal lost" Cue, SHALL repeat it every 30 seconds while the loss lasts, and SHALL stop course Cues until a fix returns. Compass updates SHALL NOT count as a fix: a position older than 2 seconds is never reused as current.
2. WHEN the GPS fix returns, THE app SHALL play a "signal restored" Cue.
3. IF the horizontal accuracy is worse than 50 m, THEN THE app SHALL play a "low accuracy" warning once per minute until accuracy improves.
4. THE app SHALL NOT speak or show the battery level.
5. THE app SHALL show a first-launch notice stating that it is a navigation aid, not a replacement for a map, compass, training or avalanche safety equipment, and that it follows a straight-line compass course without knowledge of the terrain in between (cliffs, sudden drops, cornices, avalanche terrain). The About screen SHALL repeat the terrain warning.

### R8. Audio behaviour and settings

**User story:** As a skier, I want to control how the sound behaves, so that it fits my gear and conditions.

Acceptance criteria:
1. THE app SHALL play audio through the active output (wired/Bluetooth headphones or speaker) and SHALL mix with other audio (for example music) by lowering other audio while a Cue plays.
2. THE app SHALL provide settings for: Dead band (5°–30°), Cue volume, Cue style (tones or speech), and Language (see R11).
3. WHEN the user selects "Cue style: speech", THE app SHALL speak every Cue instead of its tone (for example "Left 30", "Turn around", "On course", "GPS signal lost"), except the quiet on-course tick and the arrival tone, which stay tones. Spoken turn Cues SHALL be at least 3 s apart.
4. THE app SHALL provide a "Test sounds" screen with two lists: every tone, and every spoken phrase (turns at three sizes each way, status phrases, a distance call, "Target reached", and every "Say direction" answer), each playable on demand.
5. THE app SHALL remember all settings between launches.

### R9. Battery and cold-weather operation

**User story:** As a skier, I want the app to last a full day in the cold, so that I do not lose guidance.

Acceptance criteria:
1. WHILE guidance is active with the screen off, THE app SHALL use no more than 10% of battery per hour on a device in normal conditions.
2. THE app SHALL use only location and audio resources while the screen is off (no map rendering, no network).
3. THE app SHALL work when the user wears gloves: all controls on the guidance screen SHALL be at least 60×60 pt and the Stop control SHALL be reachable with one tap.

### R10. Privacy

**User story:** As a user, I want my location to stay on my device, so that my privacy is protected.

Acceptance criteria:
1. THE app SHALL NOT send location data, Targets or settings to any server. Map tiles are fetched from the tile server, which therefore sees the map area being viewed; the About screen SHALL say so.
2. THE app SHALL request location permission only after a user action: "When In Use" on the first tap of the locate button or the first guidance start, whichever comes first, and "Always" only when the user starts guidance, each with a plain explanation of why the position is needed.
3. WHEN location permission is denied, THE app SHALL show a screen explaining that guidance cannot work and how to enable it in Settings.
4. IF "Precise Location" is off, THEN THE app SHALL ask iOS for temporary full accuracy with a plain explanation, and IF it stays off, SHALL not start navigation and SHALL show a screen explaining how to turn Precise Location on.

### R11. Language

**User story:** As a Norwegian skier, I want the app in Norwegian, so that I understand every word and sound quickly.

Acceptance criteria:
1. THE app SHALL offer a Language setting with the choices System (default), English and Norsk.
2. WHERE the Language is System, THE app SHALL use Norwegian (bokmål) when the phone's first preferred language is Norwegian (nb, nn or no), and English otherwise.
3. THE chosen language SHALL apply to all on-screen text and to all speech, including turn phrases, status phrases, distance calls, "Target reached" and "Say direction". Speech SHALL use a Norwegian voice (nb-NO) for Norwegian. IF no Norwegian voice is installed, THEN speech SHALL switch to the English phrases with an English voice (never Norwegian words read by an English voice), and Settings SHALL say so and where to install a voice.
4. WHEN the user changes the Language, THE app SHALL switch text and speech at once, without a restart.
5. THE app SHALL format numbers for the language (for example "1,4 km" in Norwegian).
6. THE system location permission prompts SHALL be available in English and Norwegian; they follow the phone's language, because iOS shows them.
7. Settings saved by an older version SHALL keep working: the old speech language "English" becomes Language English, otherwise System.

## Out of Scope (first version)

- Headset or remote buttons for Say direction and Stop. iOS only sends them to an app that is playing audio, so they would need a silent stream running all trip (battery, and it takes over the music controls). A Siri / App Shortcut or the Action Button is the candidate for hands-free control later.

- Multiple waypoints, routes, GPX import/export.
- Apple Watch app and Android.
- Live tracking, sharing location, SOS functions.
- Terrain/avalanche analysis.
- Dead-reckoning without GPS (inertial navigation).
