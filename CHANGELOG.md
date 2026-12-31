# Changelog

Changes to Scala Quaranta, newest first. Every pull request adds a line under **Unreleased**;
when a version ships, those lines move under its number (see [RELEASE.md](RELEASE.md)), and the
player-facing ones become the App Store's "What's New" text.

Sections: **Added** (new features), **Changed** (different behaviour), **Fixed** (bugs), and
**Internal** (code, tests, tooling — not for "What's New").

## [Unreleased]

## [1.1.0] — 2026-12-31

### Added
- Bigger cards: a new Extra large card size, larger than before, for the table and for your
  hand. The sizes now run Extra small, Small, Medium, Large, Extra large; your cards stay the
  size you had chosen (the old sizes moved down a step and kept their size).
- Bigger cards when choosing what a joker stands for: they follow the table card size and use
  the space on screen.
- Italian: the whole app is now available in Italian, chosen automatically when your iPhone is
  set to Italian (or pick it for this app alone in Settings → Scala Quaranta → Language).
- Close without discarding: you can now win by laying down your last cards or adding your last
  card to a set or run on the table, with no final discard. On by default; turn it off in
  Home → Settings → Close without discarding to always end with a discard. The computers play
  the same rule.
- iPad: Scala Quaranta now runs on iPad, in portrait or landscape and in any window size. Cards
  are bigger to fill the larger screen, and on a wide screen the sets and runs on the table sit in two columns.
  Wide or short iPhone screens (like the iPhone Duo's outer screen) also get cards that fit
  top to bottom.

### Changed
- The yellow glow that shows what to do now pulses gently, so it catches the eye: on the stock and
  discard pile when it's time to draw or discard, on the set or run your selected card fits, and
  on the sets and runs you're about to lay down. It holds still if Reduce Motion is on.
- House rule: you can now discard your last card to win even if it fits a set or run on the
  table. Before, a card that fit the table could never be discarded, so you could get stuck
  holding cards that all fit. (Turning the house rule off still plays the base rules.)

### Fixed
- Choosing what a joker stands for: when there are many ways to place it (two jokers, say), the
  cards no longer shrink to fit. The list scrolls instead, with a "more below" hint until you
  reach the last option.
- Taking the discard pile's card, leaving the app and coming back no longer gets you stuck: Undo
  still works, so you can put the card back if you can't open with it. Games already stuck this
  way get Undo back after the update.

### Internal
- `LayoutScreenshots` UI test (skipped unless `TEST_RUNNER_LAYOUT_DIR` is set) saves the table,
  the joker choices and Home in portrait and landscape, to check other screen shapes.
- Added `CHANGELOG.md` and a pull request template that asks for a changelog entry.
- Localization: `Localizable.xcstrings` string catalog (English source, Italian), engine messages
  translated in the app (`Localized.swift`), `scripts/sync-strings.sh`, and an Italian UI test.
- UI tests start from the default settings (`-autostart` / `-resetState` forget card sizes,
  tips and rules), so a setting changed by hand in the simulator can't make them fail.

## [1.0.0] — 2026-12-24

First release: Scala Quaranta against one to three computer opponents (Easy, Medium, Hard), with
the 40-point opening, jokers, the optional house rule, undo, tips, turn summaries, saved games,
stats, adjustable card sizes and the rules in the app.
