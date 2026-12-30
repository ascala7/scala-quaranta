# Scala Quaranta — the rules as this app plays them

Scala Quaranta ("Scala 40") is an Italian rummy game. This page sets out the rules the engine
enforces.

The in-app rules (`App/Sources/Views/RulesView.swift`, Home → How to play) are a shorter version
of this page: change both together.

## Cards and goal

- Two standard 52-card decks plus four jokers: **108 cards**.
- Two to four players here (you and one to three computers). Each gets **13 cards**; the rest
  form the face-down stock, and its top card is turned up to start the discard pile.
- **One deal decides the game:** the first player to get rid of every card wins. Points left
  in other hands aren't counted.

## Card values

Values matter for the 40-point opening.

| Card | Points |
|---|---|
| 2 to 10 | Face value |
| J, Q, K | 10 |
| Ace | 11 in a set, at the top of a run (Q K A) or in hand; 1 at the bottom of a run (A 2 3) |
| Joker | 25 in hand; in a set or run, the value of the card it stands for |

## Sets and runs ("melds" in the code)

- A **run** is three or more cards in a row in one suit. The ace goes below the 2 or above
  the king, never both ways round: K A 2 is not a run.
- A **set** is three or four cards of the same rank, each a different suit.
- A card belongs to one set or run only.
- A **joker** stands for one specific card, which the player names when laying it. A set or
  run may hold at most **two** jokers and needs at least one real card. (Some players show a
  set joker's suit by where it's placed; the app doesn't use that convention — the suit is
  simply declared.)

## A turn

1. **Draw** the top card of the stock or of the discard pile (limits below).
2. **Lay down** sets and runs, **add** cards to any on the table, or **swap** a joker on the
   table for the real card it stands for (taking the joker into hand) — all optional.
3. **Discard** one card face up. That ends the turn.

### Opening: 40 points

- Your first sets and runs, laid in a single turn, must add up to **at least 40 points**.
- Until you've opened you can't add to sets and runs on the table or swap jokers.
- Once opened, you may lay, add and swap on any later turn. Sets and runs on the table belong
  to nobody: anyone who has opened may add to any of them.

### Taking the discard

- A card taken from the discard pile can't be discarded again the same turn.
- **Before you've opened**, you may take it only to open with it that turn (at least 40
  points, still leaving a card to discard — or laying down every card, under the
  close-without-discarding house rule). The app lets you take it and try; if you can't
  open, Undo puts it back. The computers only take it when they can open with it.

### Discarding

- **Base rule:** before opening, you may not discard a joker or a card that would play on a set
  or run on the table.
- **House rule** (the default; Home → Settings → *No discarding playable cards*): nobody may
  discard a card that plays on the table — before or after opening — **except as their last
  card**: discarding your only card closes and wins, even if it plays. So you may lay down or add
  cards to leave a single playable card, but not two or more that all play.
- **When no card is allowed:** if every card in hand is banned, any card may be discarded
  (under the house rule, only if you haven't laid down or added anything that turn).

### Closing

- Emptying your hand **closes** the game and wins it. Discarding your last card closes; you may
  lay down everything but that last card in the same turn.
- **House rule** (the default; Home → Settings → *Close without discarding*): you may also
  close by laying down or adding your last card to a set or run, with no final discard. Turned
  off, you must always keep a card to discard (laying down or adding your last card is refused).
- You may close on any turn, including your first.

### Empty stock

When the stock runs out, the discard pile is shuffled to make a new stock.

## Not played here

Scoring across several deals (and elimination at 101 points), alternative card values, the
old five-card limit on runs (with splitting), and other regional variants.
