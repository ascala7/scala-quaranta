# Releasing Scala Quaranta

The store text, URLs and form answers are in [`assets/appstore/listing.md`](assets/appstore/listing.md);
the screenshots in [`assets/appstore/screenshots/`](assets/appstore/screenshots/).

## One-time setup

- [ ] **Apple Developer Program** membership ($99/year).
- [ ] **Signing team in `App/project.yml`**: add `DEVELOPMENT_TEAM: <your team ID>` under the
      app target's `settings: base:` (the ID is in the developer account, Membership details).
      Don't set it only in Xcode's Signing tab: `xcodegen generate` rewrites the project and
      would drop it.
- [ ] **Final bundle ID**, decided before the first upload — it can never change afterwards.
      Currently `com.scalaquaranta.app` (`PRODUCT_BUNDLE_IDENTIFIER` in `App/project.yml`;
      change the UI tests' `…app.uitests` ID and `bundleIdPrefix` there to match). Changing it later means a new app: no updates for existing
      players, and their saved games and stats stay behind.
- [ ] **App Store Connect**: create the app with that bundle ID; check the name
      "Scala Quaranta" is free.
- [ ] **Support and privacy pages live**: GitHub → Settings → Pages → deploy from the branch,
      folder `/docs` (needs a public repo, or a paid plan). Open both URLs from `listing.md`.
      Note that everything in `docs/` is published, `docs/AI.md` included.
- [ ] **Store forms**: fill in from `listing.md` — category, age rating, privacy label
      ("Data Not Collected"), price, copyright, review contact.

## Every release

1. **Version and build** in `App/project.yml`:
   - `MARKETING_VERSION` — the version players see: 1.0.1 for fixes, 1.1.0 for features.
   - `CURRENT_PROJECT_VERSION` — the build number: **one higher for every upload**, even of the
     same version. App Store Connect rejects a number it has seen.
   - Then `cd App && xcodegen generate`.
2. **Tests pass**:
   ```bash
   cd Engine && swift test
   xcodebuild -project App/ScalaQuaranta.xcodeproj -scheme ScalaQuaranta \
     -destination 'platform=iOS Simulator,name=iPhone 17' test
   ```
3. **Saved games and stats still load** after updating from the previous version (see below).
4. **Privacy unchanged?** If the release adds ads, analytics, crash reporting, accounts or any
   network use, update together: `App/Sources/PrivacyInfo.xcprivacy`, the App Privacy label in
   App Store Connect, `docs/privacy.html`, and the description in `listing.md`. Encryption
   beyond Apple's own HTTPS also needs `ITSAppUsesNonExemptEncryption` revisited.
5. **Screenshots** — only if the look changed: `App/scripts/make-screenshots.sh` for the 6.9"
   iPhone set, and `DEVICE="iPad Pro 13-inch (M5)" App/scripts/make-screenshots.sh` for the 13"
   iPad set (required since 1.1 runs on iPad; written to `screenshots/ipad/`), and
   `DEVICE="iPhone Duo" App/scripts/make-screenshots.sh` for the iPhone Duo section (its outer
   screen, 1398 × 2034; written to `screenshots/duo/`). Upload all three sets.
   The product page header (`assets/appstore/header.png`, 3840 × 1646) comes from
   `App/scripts/make-header.sh` — re-run it if the logo or card art changes.
6. **Archive and upload**: in Xcode, select *Any iOS Device*, Product → Archive, then
   Distribute App → App Store Connect. (Release builds have no developer options.)
7. **TestFlight** first: install the build on a real iPhone (and on an older or small one if
   you can), play a full game at each difficulty, leave mid-game and resume.
8. **Changelog:** in `CHANGELOG.md`, rename **Unreleased** to the new version and date, e.g.
   `## [1.0.1] — 2027-01-15`, and start a fresh empty **Unreleased** above it.
9. **Submit for review** with "What's New" text (from 1.0.1 on): the version's Added, Changed
   and Fixed lines from `CHANGELOG.md` (leave out Internal).
10. **Tag** the released commit: `git tag v1.0.0 && git push --tags`.

## Keeping saved data across updates

Players keep two things between versions, and an update must be able to read both:

| What | Where | Type |
|---|---|---|
| The game in progress | `current-game.json` in Application Support | `SavedGame` (holds `GameState`) |
| Stats | UserDefaults | `PlayerStats` |

Both are plain `Codable` JSON. If an update can't decode them, the app **silently starts
fresh**: the unfinished game is dropped and — worse — the **stats are reset** and overwritten
on the next save. So, when changing any of these types (or the types inside them, such as
`Card`, `Meld`, `Event`, `RuleOptions`, `GameConfig`):

- **Add** fields as optional (or decode them with a default), never just add a required one.
  `GameState.ruleOptions` is the example: saves from before it existed load as `.base`.
- **Don't rename or remove** fields or enum cases that old saves contain.
- **Test it**: install the previous version from TestFlight (or check out its tag and run it),
  play a few turns and finish a game, then install the new build over it — the game should
  resume and the stats should be unchanged.
