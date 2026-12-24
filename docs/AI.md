# How the computer players work — and how we know they do

This document explains the three computer opponents (Easy, Medium, Hard) in Scala Quaranta:
what they think about on each turn, why they are built the way they are, and how each piece was
tested and measured. All of the code lives in the pure-Swift engine package
(`Engine/Sources/ScalaEngine/`), which has no UI dependency and runs in plain `swift test`.

---

## 1. The game the AI is playing

The app plays a **single deal** of Scala 40: whoever closes first wins. Penalty points left in
the losers' hands don't matter. So every AI decision answers one question: *does this move
make me more likely to close before anyone else?*

A turn is three linked decisions:

1. **Draw**: take the face-down stock card, or the face-up discard. Before opening, you may
   take the discard only if you open with it that turn.
2. **Play**: open with ≥ 40 points if not yet opened; lay new melds; add cards to melds on the
   table; swap real cards for jokers on the table.
3. **Discard**: one card to end the turn (closing if it is your last).

## 2. Fair play: what an AI is allowed to know

AIs never see the true game state. Each decision is made from a `PlayerView`, which contains:

- their own hand;
- the table, the discard pile, and the stock's size (not its order);
- each opponent's card count and whether they have opened;
- the public history: who drew from where, what was melded, and which cards were picked up or
  discarded.

On top of that, `Knowledge` does the card counting a careful human would do. It works out:

- which cards are still **unseen** (in the stock or hidden in opponents' hands);
- which cards each opponent is **known to hold**, because they took them from the discard pile
  and haven't played them yet.

Every move an AI proposes is applied through the same rule engine as the human's moves. An
illegal move throws an error and fails the tests.

## 3. The foundation: the meld solver

Every tier stands on one exact subproblem: **given a set of cards (jokers are wild, at most two
per meld), what is the best way to split them into melds?** `MeldSolver` answers this exactly,
not with a guess:

1. It enumerates every meld "template" the hand could build: every set and sequence, with every
   way of placing up to two jokers.
2. It searches over what remains of the hand with **memoization**. At each step the lowest
   remaining card is either left loose or covered by one of the templates that contain it. This
   visits every possible partition exactly once.
3. It turns the winning plan back into physical cards and melds.

A 13–14 card hand solves in well under a millisecond. That speed matters, because the AIs call
the solver thousands of times per decision on imagined hands. It supports three objectives:

- `maximizeMeldPoints`: used for the 40-point opening.
- `minimizeDeadwood`: penalty value left in hand.
- `maximizeCardsMelded`: fewest cards left to get rid of, which is what closing needs.

`bestOpening(_:including:)` finds the best opening that *must* contain a given card. It is used
by the "take the discard to open with it" rule.

## 4. Building blocks shared by Medium and Hard

### The planner: from a hand to a complete turn

For each sensible discard, `Planner` builds a full turn and keeps it only if the discard is
legal at the end:

1. Open (if needed and possible) or lay new melds.
2. Add loose cards to table melds.
3. Swap cards for jokers on the table.
4. Discard.

Jokers stay in hand unless they're all that's left, because a joker on the table can be swapped
away by an opponent.

The discards it tries are one card of each kind among the cards the solver can't meld. When
almost everything melds, it tries the whole hand, so closing lines are never missed.

### The evaluator: "how far am I from closing?"

`HandEvaluator` scores the hand left after a plan. Lower is better.

- **Base cost:** each loose card counts as about one card still to get rid of.
- **Outs discount:** a loose card's cost is reduced by its *outs*, the unseen cards that would
  turn it and a partner into a meld. For example, 5♥ 6♥ has many outs (any of the four 4♥/7♥
  copies still unseen, or a joker). Card counting matters here: if both 7♥ are already on the
  table, those outs are gone.
- **Not yet opened:** a penalty that grows with how far the hand is from 40 points.
- **Set-of-four bonus** (from the user's play tips): holding four of a kind (or a 4+ sequence)
  earns a small credit.
  - Three-of-a-kind plus a pair can *never* close in one draw. Drawing the card that completes
    the pair melds everything and leaves nothing to discard.
  - Four-of-a-kind plus a pair can: lay three of the four and discard the fourth.
  - Measured under the earlier house rule, which banned a playable closing discard: the held-back
    fourth card played on the three just laid, so no meld was a spare and the bonus was set to 0
    there (`quadBonusHouseRule`). Since 2026-12-24 the house rule lets the **last** card go even
    if it plays, so the spare works under both rules again; the house-rule bonus is still 0
    (it measured neutral) and is worth re-measuring. The engine still refuses any laying-down
    that leaves two or more cards that all play, and the planner skips such steps.
- **Duplicates** (from the user's play tips): two identical loose cards compete for the same
  partners, so the spare copy gets no outs credit and is discarded early. The exception is when
  the two copies point different ways (e.g. 7♥ 7♥ with 8♥ *and* 7♠) and could end up in separate
  melds.

### Discard danger: don't feed the next player

Only the **next** player can pick up your discard, so danger is measured against them alone
(`discardDanger`):

- **Jokers:** never thrown if avoidable.
- **Table extensions:** a card that extends a meld on the table is risky, because they can take
  it and play it at once.
- **Pickups** (from the user's play tips): a card that could form a set or sequence with cards
  the next player picked up and *still holds* is risky.
  - The risk grows as that player's hand shrinks: mild early in the game, strong near the end.
  - Pickups they have already melded are covered by the table-extension check instead.

## 5. The three tiers

### Easy: greedy and careless (`EasyPolicy`)

- **Play:** lays whatever the solver finds, then discards a loose card that connects to nothing.
- **Mistakes:** throws a random card 25% of the time.
- **Overlooks:** misses a useful discard-pile card 40% of the time.
- **No card counting**, no danger model, and no joker swaps.

It is meant to be beatable while still playing real Scala 40.

### Medium: exact search plus card counting (`MediumPolicy`)

- **Draw:** compares taking the discard with the *average* result of drawing from the stock.
  The stock side is estimated by sampling 8 unseen cards. It takes the discard only when that
  is clearly better.
- **Play:** scores every planner turn as *distance to closing + 0.6 × discard danger* and picks
  the lowest. A plan that closes always wins.
- **Traces:** every decision explains itself, e.g. "Chose: lay …, discard 9♣. Leaves 6 cards,
  distance 3.1, discard danger 0.0. Alternative: …". This text is what the app's *AI reasoning*
  ticker and log show.

### Hard: hold melds, then simulate close calls (`HardPolicy`)

Hard adds two things on top of Medium.

1. **Holding melds.** It opens with the *cheapest* subset of melds that reaches 40 (fewest
   cards exposed), then keeps further melds in hand until it can close. This denies opponents
   places to dump cards and jokers to swap. On its own this was worth about 58% against Medium.
2. **Perfect-information Monte Carlo on close calls.** When Medium's top plans score within
   0.75 of each other, Hard checks them by simulation:
   - It deals **12 plausible worlds**: opponents' hidden hands and the stock order, shuffled
     randomly but consistent with everything it has seen, including cards opponents are known
     to hold.
   - In each world it plays every candidate plan forward **3 rounds**, with Medium making
     everyone's moves.
   - It scores each plan by how often it closes first, or how close it ends up. A small prior
     keeps Medium's own preference.
   - All candidates face the *same* worlds (common random numbers), so the comparison is fair.

   Clear-cut decisions skip simulation, which keeps Hard fast enough to play interactively.

Simulating the **draw** decision as well was tried and measured *worse*: it was noisy and slow
for little gain. Hard therefore draws like Medium.

## 6. How it was tested

### Correctness: unit tests (`swift test`, ~45 s)

57 tests in `Engine/Tests/ScalaEngineTests/`:

| Area | What's checked |
|---|---|
| Cards | 108-card deck, ids, parsing (`"7S JK"`), values |
| Melds | sets and sequences, ace low/high, no wrap K-A-2, max two jokers, which card a joker stands for, extending either end |
| Solver | known hands give known optimal partitions; **a brute-force reference solver** cross-checks the fast solver on random hands; forced-inclusion openings |
| Rules | 40-point opening, discard bans before opening, can't discard the card just taken, take-the-discard-to-open rule, closing, reshuffling an empty stock, every card conserved |
| Fuzz | a random-but-legal bot plays dozens of full games; the rules must never deadlock a player |
| AI | AIs never make an illegal move across many seeded games; openings are always ≥ 40; Medium beats Easy and Hard's static layer beats Easy over seeded matches; set-of-four, duplicate and pickup heuristics behave as designed on hand-built positions |

Everything uses a seeded random generator, so every failure can be reproduced exactly.

### Strength: seat-swapped tournaments (release build)

Win rates come from head-to-head **2-player matches**. Each deal is played *twice* with the
seats swapped, so neither side gets the luckier cards or the first move.

That second point matters. An early version of the harness let one side always move first,
which inflated its results; swapping seats fixed it.

| Matchup | Result |
|---|---|
| Medium vs Easy | **69%** (208/300) |
| Hard vs Easy | **75%** (224/300) |
| Hard vs Medium | **59%** (177/300) |

<sub>300 games each, 2026-12-10, with every heuristic in this document turned on, base rules.</sub>

Under the house rule (the app's default), 200 games each, 2026-12-10: Medium vs Easy **67%**
(134/200), Hard vs Easy **72.5%** (145/200), Hard vs Medium **59%** (118/200). That's the same
order and, within the error, the same margins. Tournaments now play the house rule; set
`BASE_RULES=1` for the base rules.

How to read the numbers:

- At 300 games the standard error is about ±3 percentage points; at 1000 games about ±1.6.
- Results under ~100 games were never trusted.
- An A/B result of *exactly* 50.0% is a warning sign, not a tie. It means the variant either
  isn't being applied or never changes a decision. One such run was traced to a shell quoting
  bug, which led to the `decisionDiff` check below.

Each idea was measured on its own against the version without it:

| Change | Result | Kept? |
|---|---|---|
| Hold melds after opening | 58% vs Medium | yes (Hard) |
| Simulate draws in Hard | worse than static draw | no |
| Set-of-four bonus | 50.8% (600 games) | yes: natural play, fewer stuck turns |
| Set-of-four bonus under the house rule | 49.9% / 50.2% with holding (1000 games); changes 3 of 3,573 decisions | no: no meld is a spare there |
| "No spare discard" penalty | no effect | no |
| Throw spare duplicates | 51.1–51.9% (1000 games) | yes |
| Pickup danger by game stage | neutral vs the computer tiers | yes: aimed at human opponents |
| Both play tips combined | 52.1% (1000 games) | yes |

### Measuring mechanisms, not just win rates

Some ideas fix situations too rare to move a win rate in a feasible number of games. For those
we measured the situation directly:

- **Stuck turns:** a scripted self-play counted turns where every card melds but nothing can be
  spared to discard. These happen in about 7–12% of games; the set-of-four bonus reduced them.
- **Decision changes:** the `decisionDiff` test counts how often a variant picks a different move
  than stock Medium. The duplicate rule changes about 9% of decisions; the pickup rule about 4%.
  The pickup rule's neutral result against computers is expected: the computer tiers rarely
  build around pickups the way people do.

### In the app

XCUITests drive the real app on the simulator. They use launch arguments to fix the seed, skip
the menus, speed up the AI and pre-play turns. Scenarios were found by scripting the engine
(e.g. "a deal where the computer takes your discard"). They cover:

- splash → setup → table;
- a full human turn, including the AI reasoning log;
- a 40-point opening plus undo;
- drag-to-reorder;
- the joker-choice picker;
- the banner announcing a computer taking the discard.

## 7. Reproducing the numbers

```bash
cd Engine
swift test                                            # all unit tests

# Difficulty ladder (release build; ~10 min at 300 games)
SCALA_TOURNAMENT=1 SCALA_GAMES=300 swift test -c release -Xswiftc -enable-testing --filter tournament

# A/B one Medium knob against stock Medium (pass each setting as its own word)
AB=1 DUP_PCT=100 SCALA_TOURNAMENT=1 SCALA_GAMES=1000 swift test -c release -Xswiftc -enable-testing --filter tournament

# How often variants change a decision
SCALA_DIFF=1 swift test -c release -Xswiftc -enable-testing --filter decisionDiff

# Print sample decision traces
SCALA_TRACES=1 swift test --filter printTraces
```

## 8. Ideas not yet explored

- **Opponent hand inference:** use what opponents *discard* (and don't pick up), not only what
  they pick up, to guess what they're collecting.
- **Multi-player tuning:** all measurements so far are 2-player. With 3–4 players the
  next-player danger model matters more, and should be re-measured.
- **Smarter Hard rollouts:** more worlds and deeper horizons on the final turns, where decisions
  matter most and hands are small (cheap to simulate).
