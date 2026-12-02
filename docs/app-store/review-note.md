# Note for App Review (draft)

Paste into App Store Connect → App Review Information → Notes. English only; reviewers read English. A person checks it before each submission.

---

Whiteout Navigator guides skiers to a point they choose on a topographic map, by sound only, when fog or snow means they cannot see. It is a navigation aid, not a safety device. The app shows a safety notice on first launch.

**Why background location (Always).** Users ski with the screen off and the phone in a pocket, often for an hour or more. Guidance only works if the app keeps getting the position and plays turn cues while in the background. Background location runs only while navigation is active. It stops when the user taps Stop or reaches the target, and the blue location indicator is shown the whole time. On the map screen without navigation, the app uses location only while it is open.

**Why background audio.** The turn cues (tones or speech) are the main output. They must play with the screen locked.

**Why precise location.** The app guides along a straight line to a target a few hundred metres to a few kilometres away. An approximate location can be kilometres wrong, so the app asks for temporary full accuracy when navigation starts.

**No account, no data collected.** Position, targets and settings stay on the device. Map tiles are loaded from OpenTopoMap (tile.opentopomap.org), and the map credits are always shown on the map screen.

**How to try it**
1. Accept the safety notice. Allow location when asked.
2. Long-press anywhere on the map to set a target, then tap **Start Navigation**.
3. The black navigation screen shows the turn direction, the distance and the heading. With sound on you hear the turn cues. Walk or turn the phone to hear them change.
4. Tap **Stop** to end navigation. Background location stops at once.
5. Settings → **Test sounds** plays every cue without moving.

(person) If the reviewer cannot move outdoors, also add a short screen recording of a real trip. The built-in simulation is only in debug builds today.

Contact: (person) name, phone, e-mail.
