# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**Scala Quaranta (Scala 40)** — a native iPhone implementation of the Italian rummy
game, played as a human vs. 1–3 computer opponents. Game rules live in
[`GAME_RULES.md`](GAME_RULES.md); product requirements in [`REQUIREMENTS.MD`](REQUIREMENTS.MD).

### Product decisions (locked)

| Decision | Choice |
|---|---|
| Platform | Native iOS, Swift, **SwiftUI**: iPhone (portrait) and iPad (any orientation, resizable) |
| Deployment target | **iOS 18.0**, forward-compatible through iOS 27+ |
| Game scope | **Single deal** — whoever closes wins (no match-to-101 scoring yet) |
| Players | 2–4; human + computers only (no multiplayer/networking) |
| AI difficulty | Easy / Medium / Hard — **tiered techniques** (see [AI Design](#ai-design)) |
| Rule variants | **Base rules** plus two house rules, both default on: no playable discards, and close without discarding; other variants not played |
| Project generation | **XcodeGen** (`project.yml`); pure logic is a SwiftPM package |

> Development happens on `main`. The history was squashed to a single commit
> ("Scala Quaranta 1.0") before the repo went public; earlier work, including an abandoned
> Expo/React Native version, isn't in it.

## Architecture

The codebase is split so that **all game logic and AI are pure Swift with no UI
dependency**, making them fast and deterministic to unit-test without a simulator.

```
scala-quaranta/
├── Engine/                      # SwiftPM package — PURE logic, no SwiftUI/UIKit
│   ├── Package.swift
│   ├── Sources/ScalaEngine/
│   │   ├── Model/               # Card, Suit, Rank, Deck, Hand, Meld, GameState
│   │   ├── Rules/               # meld validity, 40-pt opening, legal moves, scoring
│   │   ├── Solver/              # MeldSolver: optimal partition of a hand into melds
│   │   └── AI/                  # TurnPolicy protocol + Easy/Medium/Hard players
│   └── Tests/ScalaEngineTests/  # `swift test` — fast, deterministic, no simulator
└── App/                         # SwiftUI app target (thin layer over ScalaEngine)
    ├── project.yml              # XcodeGen spec → regenerates ScalaQuaranta.xcodeproj
    └── Sources/                 # Views, view models, table layout, assets catalog
```

**Dependency rule:** `App` depends on `ScalaEngine`; `ScalaEngine` depends on
nothing (Foundation only). Never import SwiftUI/UIKit into `ScalaEngine`.

## Build & Test

### Engine (primary dev loop — no simulator needed)
```bash
cd Engine
swift build
swift test                    # run all engine + AI unit tests
swift test --filter MeldSolver # target a suite
```

### App (requires XcodeGen + simulator)
```bash
brew install xcodegen         # one-time
cd App && xcodegen generate   # (re)build ScalaQuaranta.xcodeproj from project.yml
xcodebuild -project App/ScalaQuaranta.xcodeproj -scheme ScalaQuaranta \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

### Simulator run + visual verification
```bash
xcrun simctl boot "iPhone 17"
xcrun simctl install booted <path/to/ScalaQuaranta.app>
xcrun simctl launch booted <bundle-id>
xcrun simctl io booted screenshot /tmp/table.png   # then Read the PNG to inspect layout
```
Bundle id `com.scalaquaranta.app`. **Launch arguments** (for screenshots / UI tests) skip the
splash and setup: `-autostart YES -players 2..4 -difficulty easy|medium|hard -seed N -fastAI YES
-prefillTurns N -developerMode YES -showReasoning YES` (AI reasoning is a Debug-build developer
option: `Settings.developerMode`, off by default, absent in Release). `-prefillTurns` pre-plays N turns with Medium for every
seat (including yours) so the table has melds; it can occasionally finish the game. First
launch after install takes a few seconds: wait ~8 s before taking a screenshot.
Card art: `App/scripts/make-card-assets.sh` regenerates the card images in `Assets.xcassets` from
`assets/cards/`. App icon: `App/scripts/make-app-icon.sh` renders the SwiftUI view `AppIconArt`
(`Views/AppIconArt.swift`, the splash `Logo` + name) to a 1024 px opaque PNG — re-run it after
changing the logo. The launch screen is the `LaunchBackground` colour (felt green), so there's no
white flash before the splash. App Store screenshots: `App/scripts/make-screenshots.sh` runs the
`AppStoreScreenshots` UI test (seeded scenes, skipped in normal runs) on the iPhone 17 Pro Max
(6.9", 1320 × 2868) and writes `assets/appstore/screenshots/1-splash.png … 8-rules.png`;
`DEVICE="iPad Pro 13-inch (M5)"` writes the 13" iPad set to `screenshots/ipad/`, and
`DEVICE="iPhone Duo"` the Duo set to `screenshots/duo/`. The product page header
(`assets/appstore/header.png`, 21:9) is rendered by `App/scripts/make-header.sh` from the logo and card art.

UI automation flows live in an **XCUITest** target (`App/UITests`: splash→setup→table, a full
human turn round-trip with the AI reasoning log, a seeded 40-point opening + undo, drag-to-reorder,
the ambiguous-joker picker, the discard-pickup banner, hiding the results to view the table, and
resume-after-relaunch + stats). Taps right after splash → home can be swallowed by the fade:
use `tapDeal`.. The hand overlaps, so tests tap a card's visible left
strip, not its center. Seeded scenarios were found by scripting the engine (2 players: even seed
⇒ you move first). Action-sheet buttons appear twice in the accessibility tree: use `.firstMatch`.

Card animation: every `CardView` carrying a card gets `matchedGeometryEffect(id: card.id)` in a
table-wide namespace (environment `cardNamespace`), so state changes inside `withAnimation` fly
cards between hand, piles, table and opponents' fans. Face-down cards (stock top, opponent fans)
carry identity but never render the face; opponent fans use a rank-neutral order so positions
leak nothing. Lay out with `.position`, not `.offset` — matched geometry reads layout frames.
Previews that aren't the real card (joker-choice picker, announcement banner) set
`cardNamespace` to nil so they don't steal the flight. Table rows take melds by value: undo can
shrink the table before stale rows are torn down.

Saving & stats: `GameStore` keeps the unfinished game as JSON in Application Support
(`GameState` is `Codable`; the AI's RNG is saved too, so play continues identically); saved on
deal, after every turn, after your draw (stock or discard), after Undo, and when the app leaves the
foreground. The save includes the Undo steps (`SavedGame.undoStack`; nil in 1.0 saves, which
rebuild the take-the-discard step with `GameState.returningDiscard()` so nobody is stuck). `StatsStore`
(UserDefaults) records a game when it ends or is abandoned for a new one (a loss). Scripted
launches (`-autostart`) never persist; `-resetState YES` clears both at launch (UI tests).
Pacing lives in `GameConfig` (`aiStepDelay` 0.9 s, `flightSeconds` 0.75; `-fastAI` shrinks both).

Screen shapes: card sizes come from `TableView.sizeBasis` (`min(width, height × 0.52)`, or
× 0.75 in a large window — shorter side ≥ 600 pt: iPad, Duo unfolded — so iPad cards fill the
screen), not the width alone, so landscape and the iPhone Duo's short outer screen get cards that
fit top to bottom; a table at least 1.5× that basis wide shows the owner groups in two columns. Check a
layout change with `TEST_RUNNER_LAYOUT_DIR=… xcodebuild test … -only-testing:ScalaQuarantaUITests/LayoutScreenshots`
on an iPad or the iPhone Duo (no simulator download needed). The Duo's UI tests and screenshots
use its outer screen (1398 × 2034, an App Store size); the inner one stays dark in the simulator
(`simctl io … screenshot --display=1` for a manual shot). If the Duo simulator stops responding
(installs time out, the test runner won't launch), shut it down and boot it again.

Guides: the yellow "what to do" glow (piles, the meld a selected card fits, staged melds) is
`pulsingGlow(_:)` in `CardView.swift` — a repeating animation, still under Reduce Motion; it keeps
one view structure on or off so matched-geometry flights aren't broken.

Table UX: computers get random Italian names (seeded from the deal seed, so UI tests are stable);
each seat has a colour (`seatColor`) used on its badge and on the group of melds it laid
(owners come from `Event.melded` history). A computer taking the discard shows a banner with
the card and pauses 3× the AI step delay. Taking the discard is undoable for the human (the card
was face up, nothing is revealed). Verify table layout against
[`assets/examples/example-layout.png`](assets/examples/example-layout.png).

**Toolchain present:** Xcode 27.2, Swift 6.4.2, iOS 27.2 + 26.2 runtimes, iPhone 17/18 sims,
xcodegen 2.49.

## Game Rules (engine must enforce)

Double deck: 104 cards + 4 jokers = **108 cards**. Deal **13** to each player; rest
form the stock, top card flipped to start the discard pile.

- **Turn:** draw (stock, or discard-top — if not yet opened, only to open with it that turn) → optionally meld/extend → discard.
- **Melds:** sequences (≥3 same suit, consecutive; Ace high or low, not wrapping K-A-2);
  sets (≥3 same rank, distinct suits). Melds cannot share a card.
- **Jokers:** at most **two** per meld (≥1 natural card); must represent a specific card. 25 pts in hand;
  takes represented card's value in a meld. (Positional suit-indication convention is a
  variant — NOT enforced; player/AI just declares which card it stands for.)
- **Opening:** first meld(s) laid in one turn must total **≥ 40 points**. No extending
  table melds until opened. Unopened players may not discard a joker or a card that
  extends a table meld.
- **Scoring values:** 2–10 face; J/Q/K = 10; Ace = 11 (set/high seq/in hand) or 1 (low seq).
- **Closing:** empty your hand. Discarding the last card closes; under the house rule
  `RuleOptions.closeWithoutDiscard` (default on, user's rule 2026-12-30) laying down or adding the
  last card closes too, with no discard (`TurnRules.minimumHandAfterMelding(rules)` is 0, and a
  meld/extend that empties the hand finishes the game). Off, a melding action must keep a card
  (`.mustKeepCardToDiscard`). Closing is allowed on any turn, including a player's first.
- **Stock depletion:** reshuffle discard pile into a new stock.
- **Discard pile:** a card taken from the discard pile can't be discarded the same turn. Before
  opening it may be taken only to open with it that turn (≥ 40, leaving a card to discard):
  `TurnRules.canOpen(taking:hand:)` / `opening(using:hand:)`, `GameState.mustOpenWith`,
  `MeldSolver.bestOpening(_:including:)`.
- **Engine interpretation:** if discard bans leave no legal card, any card may be discarded.
  Taking the discard before opening is never refused up front (`drawDiscard`); the player must
  then open with it (`mustOpenWith`) or has no legal move, and the app's Undo returns the card.
  `canDrawDiscard` means "taking it can lead to a legal turn": the AIs take it only then.
- **House rule (default, `RuleOptions.noPlayableDiscards`):** playable cards can't be discarded,
  even after opening — **except the last card in hand**, whose discard closes (user's rule,
  2026-12-24; `TurnRules.discardViolation(…closing:)`); a melding action that leaves no legal discard is refused
  (`.mustKeepDiscardableCard`), and the any-card fallback applies only if nothing was melded this
  turn (`GameState.meldedThisTurn`). Stored per game (`GameState.rules`; saves from before it
  load as `.base`, and saves without `closeWithoutDiscard` load with it off); `deal(…rules:)` and
  the position init default to `.house` (both rules on; `.base` has both off). App settings:
  Home → Settings (`Settings.noPlayableDiscardsKey` / `closeWithoutDiscardKey`, launch args
  `-noPlayableDiscards NO`, `-closeWithoutDiscard NO`). The planner also tries a plan with no
  discard (`TurnPlan.discard` nil) that melds the whole hand, checking every step keeps a legal
  discard as the engine does. The
  planner skips steps that would make its chosen discard playable. Engine tests use `.base`
  unless they say otherwise; AI tournaments play `.house` (`BASE_RULES=1` for base).

## AI Design

This is the core of the project. Every AI move is produced by a `TurnPolicy` and
returns a **decision trace** (human-readable reasoning) so play is introspectable —
surfaced in a debug overlay to show *why* the AI played a move.

### The foundation: MeldSolver
Every tier is built on one subproblem: **given a multiset of cards (jokers as
wildcards), partition it into valid melds maximizing melded points / minimizing
deadwood, subject to no-card-in-two-melds.** With 13–14 cards this is solved exactly
via **branch-and-bound with memoization** (candidate meld enumeration + pruning), not
brute force. All higher reasoning calls the solver on hypothetical hands.

### A turn = three coupled decisions
1. **Draw:** stock vs. discard-top — compare marginal hand value with/without the discard card.
2. **Meld:** whether to open (need ≥40), which new melds to lay, which melds to extend, joker swaps.
3. **Discard:** which card minimizes expected deadwood and opponent benefit.

### Difficulty tiers (technique increases with difficulty)
- **Easy** — greedy rule-based heuristics, shallow lookahead, injected randomness/mistakes
  (sometimes suboptimal discards, no opponent tracking). Beatable and fast.
- **Medium** — full MeldSolver on its own hand + **expected-value discard** using
  card-counting (tracks seen/remaining cards to estimate draw probabilities). Opens
  sensibly at ≥40; avoids obviously feeding opponents via discard-pile memory.
- **Hard** — **Perfect-Information Monte Carlo (determinized rollouts)**: samples
  plausible hidden hands/stock orderings consistent with observations, plays out each
  with the Medium policy, and picks the move with best expected outcome. Models opponent
  threat (what they've drawn from discard, likely melds) and weighs holding to improve
  vs. racing to close. Strongest, still backed by the exact solver.

### As built (engine `AI/`)
- **Objective:** single deal, so only closing first matters — penalty points are irrelevant.
  Plans are scored by *distance to closing* (`HandEvaluator`: unmelded cards, discounted by
  outs among unseen cards, plus a penalty while unopened), using solver objective
  `.maximizeCardsMelded`.
- **Planner:** for each candidate discard, builds a full play (open/lay, extend table melds,
  swap jokers) then checks discard legality. Jokers are kept in hand unless all that's left.
- **Easy** = greedy planner + 25% random discards + overlooks useful discards 40% of the time.
- **Medium** = planner scored with card-counting evaluator + discard danger for the *next*
  player only (they alone can take it; uses their pickup history) + sampled stock-vs-discard EV.
- **Hard** = Medium search but **holds melds**: opens with the cheapest ≥40 subset and keeps
  further melds in hand until closing (denies opponents dump targets/joker swaps) — this alone
  is worth ~58% vs Medium. PIMC rollouts (12 determinizations × close-call plans, 3 rounds,
  Medium rollouts) pick among plans within 0.75 of the best. Simulating *draws* measured
  worse, so draws use the static EV.
- **Set of four:** the evaluator credits holding a meld of 4+ (`quadBonus` 0.3) — a built-in
  spare for the closing discard (triple + pair can't close in one draw; quad + pair can). Win-rate
  neutral, slightly fewer "everything melds, nothing to discard" turns when holding melds.
  Under the house rule it was set to 0 (`quadBonusHouseRule`; measured 49.9–50.2% on vs off)
  when the rule still banned a playable closing discard; since the last-card exception the spare
  works there too, so re-measure before relying on either value.
- **Human heuristics (user's play tips):** a spare loose duplicate gets no outs credit plus a small
  tie-break (`duplicateCredit` 0), unless the copies have partners in different directions
  (`fitsTwoMelds`) — 51–52% vs without. Discard danger from the next player's pickups counts
  only pickups still held and scales with their hand size (`PickupDanger.byStage`/`heldOnly`,
  0.5 per related pickup, cap 1.2) — neutral vs the computer tiers, aimed at humans. A/B a knob:
  `AB=1 DUP_PCT=0 PICK_STAGE=1 … SCALA_TOURNAMENT=1 SCALA_GAMES=1000 swift test -c release
  -Xswiftc -enable-testing --filter tournament` (in zsh pass each setting as its own word).
  `SCALA_DIFF=1 … --filter decisionDiff` counts how often a variant changes a decision — run it
  when an A/B comes out at exactly 50%.
- **Measured ladder** (2p, seat-swapped pairs, release, 300 games, 2026-12-10): Medium 69% vs
  Easy; Hard 59% vs Medium, 75% vs Easy. Under the house rule (200 games): 67%, 59%, 72.5%. Full write-up: [`docs/AI.md`](docs/AI.md). Re-run: `SCALA_TOURNAMENT=1 SCALA_GAMES=200 swift test -c release
  -Xswiftc -enable-testing --filter tournament`. Traces: `SCALA_TRACES=1 swift test --filter printTraces`.

### Testing the AI
Pure and deterministic (seeded RNG): unit tests assert solver optimality on known
hands, legality of all generated moves, and tier behavior (e.g. Hard beats Easy over N
seeded games; AI never makes an illegal move; opening always ≥40).

## Assets

Card art in [`assets/cards/`](assets/cards/): an SVG deck by Adrian Kennard (www.me.uk/cards, CC0),
files named `<rank><suit>.svg` (ranks `A 2–9 T J Q K`, suits `C D H S`), backs `1B`/`2B`, jokers
`1J`/`2J`. `App/scripts/make-card-assets.sh` builds the catalog (asset names like `Hearts_10`,
`card_back`, `joker`; vector-preserving); `BACK`/`JOKER` at its top choose the
designs (red back, colour joker). Each SVG is first run through `flatten-svg.py`: Apple's SVG
renderer misplaces `<symbol>`/`<use>` instances (pips and corner indices land zoomed and
offset), so every use is inlined as a transformed group. Check new art by rasterising it with
AppKit (same renderer as iOS), not a browser. Cards are 2.5 × 3.5 (`cardAspect` 1.4, corner 5%).

## Conventions

- **Every pull request adds a line to [`CHANGELOG.md`](CHANGELOG.md) under Unreleased**
  (Added / Changed / Fixed / Internal), written player-facing so it can go straight into the App
  Store's "What's New". Work happens on a branch per change, merged to `main` by pull request.
- The in-app rules (`Views/RulesView.swift`, Home → How to play) summarise
  [`GAME_RULES.md`](GAME_RULES.md) as played here: change both together.
- Confirmations use `.alert` with an explicit Cancel, not `.confirmationDialog`: on iOS 27 a
  dialog dismissed by tapping outside it made the next presentation fail (every other tap).
- **Languages: English and Italian.** All player-facing text goes through
  `App/Sources/Localizable.xcstrings`: string literals in `Text`, `Button`, etc. are picked up
  automatically; text built as a `String` must use `String(localized:)` (a plain `String` passed to
  `Text` is shown untranslated). Engine text stays English and is translated in the app
  (`Model/Localized.swift`: rule errors, "a set and 2 runs"). After changing text, run
  `App/scripts/sync-strings.sh`, which lists strings missing Italian; translate them (Italian
  terms: tris, scala, aprire, chiudere, calare, attaccare, mazzo, scarti, jolly). iOS picks the
  iPhone's language; `-AppleLanguages "(it)"` forces Italian (UI test `testItalian`).
- Player-facing text says **set / run** ("sets & runs"), never "meld" (`Meld.noun`,
  `Meld.phrase`); "meld" stays the code term.

- Keep `ScalaEngine` UI-free and side-effect-free where possible; `GameState`
  transitions are pure functions returning new state (easy to test and to drive from AI rollouts).
- Prefer value types (`struct`/`enum`) for model and game state.
- Every AI decision carries a trace string; never emit an illegal move — assert legality in debug.
- Regenerate the Xcode project with `xcodegen generate` after editing `project.yml`;
  never hand-edit `.pbxproj`.
