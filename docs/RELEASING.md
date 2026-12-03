# Releasing Whiteout Navigator

How a version goes from a pull request to the App Store. Steps marked **(person)** need an Apple account, a signing identity or a decision, and cannot be done by CI or a crew.

## 1. Versions and tags

The version comes from the commit messages, not from a file.

| Commit starts with | Effect on the version |
|---|---|
| `fix:` | patch, 0.2.0 → 0.2.1 |
| `feat:` | minor, 0.2.0 → 0.3.0 |
| `BREAKING CHANGE` in the body, or `feat!:` | major, 0.2.0 → 1.0.0 |
| `docs:`, `test:`, `ci:`, `chore:` only | no new version: the release step skips quietly |

- Every pull request to `main` gets a prerelease tag `<version>-rc-pr-<n>-<sha>` once its tests pass (`.github/workflows/test-and-prerelease-on-pr.yaml`).
- Merging the pull request deletes its prereleases and creates the release tag `<version>` with a GitHub release (`.github/workflows/tag-and-release-on-pr.yaml`).
- The build number (`CFBundleVersion`) must go up for every upload to App Store Connect, also for two builds of the same version.

> **Not automated yet:** `App/Info.plist` still holds a fixed `CFBundleShortVersionString` (1.0) and `CFBundleVersion` (1). Until the build reads them from the tag, set both by hand before archiving (step 3).

## 2. Before each release

- [ ] All checks on the pull request are green: core tests, the Xcode project matches `project.yml`, and the app build and tests on the iOS Simulator.
- [ ] The device checklist (task 37, `docs/requirements-review.md`) is run on a real iPhone for anything that touches location, audio, the background or the compass. Write the results in `docs/device-test-results.md`.
- [ ] New user-facing text is in English and Norwegian.
- [ ] `App/Resources/PrivacyInfo.xcprivacy` is still true: no tracking, no collected data, and every required-reason API is listed.
- [ ] The safety notice and the App Store texts still say it is a helper, not a safety device.
- [ ] The map credits and Apple's Legal link are visible on the map screen.

## Store screenshots

Run `scripts/app-store-screenshots.sh`. It needs the internet for the map tiles. It takes the map with a target, aiming with the heading line before a target is set, navigation, offline maps and settings in English and Norwegian, at the 6.9-inch size App Store Connect asks for, and saves them in `docs/app-store/screenshots/en/` and `docs/app-store/screenshots/nb/`. The status bar is set to 9:41 with full battery and signal, and the position moves slowly so the heading line shows. Upload them in App Store Connect under the version's screenshots **(person)**.

## 3. Build and upload **(person)**

1. Check out the release tag: `git checkout <version>`.
2. Set `CFBundleShortVersionString` to the tag (for example `0.3.0`) and raise `CFBundleVersion` by one. Do not commit this.
3. Run `xcodegen generate` (version 2.49.0, the same as CI).
4. In Xcode: choose **Any iOS Device**, then **Product → Archive**.
5. In the Organizer: **Distribute App → App Store Connect → Upload**. Signing uses the team in `project.yml`.

## 4. TestFlight first **(person)**

1. In App Store Connect, wait until the build has finished processing.
2. Add it to the internal testers group. Test outdoors when you can.
3. For a larger change, add the external testers group too. Their first build needs a short Beta App Review.
4. Fix anything found with a new pull request. That gives a new version or a new build number, and you go back to step 3.

## 5. Release to everyone **(person)**

1. Create the new App Store version in App Store Connect, using the same number as the tag.
2. Choose the TestFlight build, fill in "What's New" in English and Norwegian, and attach the review note (`docs/app-store/`, once it exists).
3. Turn on **phased release**. The update then reaches users over 7 days, and you can pause it.
4. Submit for review.
5. After approval, release it. With phased release on, watch for crash reports and feedback in the first days.

## 6. Urgent fix

1. Open a pull request with a `fix:` commit. Keep it small.
2. Merge it once it is green. That gives a patch tag, for example `0.3.1`.
3. Build and upload it (step 3), and give it a quick check in TestFlight.
4. Submit it. If the fix cannot wait, ask for an **expedited review** in App Store Connect.
5. If a phased release of the broken version is still running, pause it.

## Still needed from a person

- Apple Developer Program membership and the App Store Connect app record.
- The final app name, the logo and approval of the App Store texts.
- Optional, later: CI upload to TestFlight. It needs the signing certificate and an App Store Connect API key stored as repository secrets.
