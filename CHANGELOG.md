# Changelog

Changes to Scala Quaranta, newest first. Every pull request adds a line under **Unreleased**;
when a version ships, those lines move under its number (see [RELEASE.md](RELEASE.md)), and the
player-facing ones become the App Store's "What's New" text.

Sections: **Added** (new features), **Changed** (different behaviour), **Fixed** (bugs), and
**Internal** (code, tests, tooling — not for "What's New").

## [Unreleased]

### Changed
- House rule: you can now discard your last card to win even if it fits a set or run on the
  table. Before, a card that fit the table could never be discarded, so you could get stuck
  holding cards that all fit. (Turning the house rule off still plays the base rules.)

### Fixed
- Taking the discard pile's card, leaving the app and coming back no longer gets you stuck: Undo
  still works, so you can put the card back if you can't open with it. Games already stuck this
  way get Undo back after the update.

### Internal
- Added `CHANGELOG.md` and a pull request template that asks for a changelog entry.

## [1.0.0] — 2026-12-24

First release: Scala Quaranta against one to three computer opponents (Easy, Medium, Hard), with
the 40-point opening, jokers, the optional house rule, undo, tips, turn summaries, saved games,
stats, adjustable card sizes and the rules in the app.
