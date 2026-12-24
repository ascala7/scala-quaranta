# Requirements

Game rules are in [GAME_RULES.md](GAME_RULES.md); this file covers the app.

## Wording

- The app says **set** (same rank: 7♠ 7♥ 7♦) and **run** (a sequence in one suit: 5♥ 6♥ 7♥),
  together "sets & runs", never "meld". The button that groups selected cards reads
  **Make set** or **Make run** to match the selection; **Lay down** puts them on the table

## App and navigation

- The app opens with a welcome splash page with a generic logo, then the Home screen
- The game is called "Scala Quaranta" everywhere the player sees its name (home screen, icon,
  splash, Home)
- The app icon is the splash logo with the name "Scala Quaranta"; the launch screen is the same green
  as the splash, so opening the app doesn't flash white
- Home screen:
  - Resume the game in progress (shown with the opponents, difficulty, whose turn it is and how
    many cards you hold)
  - Start a new game: 2–4 players (you plus computers; no other humans), computer difficulty
    Easy, Medium or Hard
  - Starting a new game while one is in progress asks first, because the unfinished game counts
    as a loss
  - View stats
  - How to play: the rules as played in the app, using the set/run wording, including the
    house rule when it's on
- The table's menu and the results screen have a "Home" option; going Home keeps the game saved
- Saving: the game in progress is saved as it's played. After leaving or closing the app, Home
  offers to resume it exactly where it was left, including partway through a computer's turn
- Stats across all games, viewable from Home:
  - Games played, wins and win rate, and wins per difficulty
  - Openings (games in which you opened), sets & runs laid (opening ones included), and jokers used
    (jokers you put on the table, in new sets & runs or added to existing ones)
  - A game abandoned for a new one counts as played and lost
  - Stats can be reset
- Languages: English and Italian, following the iPhone's language (or the per-app language in
  Settings); any other language gets English
- Card size, separately for the table and the hand: Extra small, Small, Medium, Large, Extra large (Home →
  Settings, and the table's menu to adjust mid-game). Table cards default to Medium, hand cards
  to Small (1.0's Large and Medium: version 1.1 renamed the sizes a step down, keeping each
  player's chosen size, and added a bigger Extra large). The stock and discard pile follow the table size. Other text follows the iPhone's Text Size setting
- Settings on Home: show tips; and the house rule "no discarding playable cards" (on by
  default; see [GAME_RULES.md](GAME_RULES.md#discarding)). With it on, no one may discard a card
  that fits a set or run on the table even after opening — except their last card, which may be
  discarded to win — and you can't lay down cards so that two or more such cards are left. The rule applies to new games; a game in progress keeps the rule it
  started with

## The table

- The table should look similar to, but doesn't have to exactly match,
  [assets/examples/example-layout.png](assets/examples/example-layout.png)
- Computer opponents get random Italian names each game
- Sets & runs on the table show who laid them: grouped by player, labelled and colour-coded to match
  that player's seat
- The player can undo what they lay down or add within a turn (and taking the discard, since that
  card was face up), until they discard
- Developer feature: the AI's reasoning can be shown as a ticker on the table, with a full log
  from the menu. Only in Debug builds, behind a "Developer options" switch in Settings (off by
  default); Release builds never show it

## Hand management

- The hand is dealt sorted by number, then suit (aces first, jokers last); this is the default sort
- The hand can also be sorted by suit or by number; newly drawn cards are added at the right end
- The player can reorder their hand by dragging cards left/right. While dragging, the card keeps
  its place in the fan's stacking order (it slides behind cards to its right and in front of
  cards to its left), so the corners of the other cards stay visible; the dragged card is raised
  and highlighted

## Following the play

- Card movements are animated: drawing, laying down, adding to sets & runs, joker swaps and discarding,
  for the player and the computers alike
- Pacing: card movements are slow enough to follow (about ¾ s per flight) and computers pause
  between actions
- A line under the table shows what's happening (whose turn, opening points staged, who won)
  and tips on what to do next. Tips can be turned off (Settings on Home, or the table's menu);
  status lines always show
- When it's the player's turn, a "Your turn" badge appears (with a haptic tap) and stays until
  they draw
- When a computer takes the discard, the player is told clearly: a banner showing the card and
  who took it, and a pause long enough to read it
- Every opponent's badge shows the same things wherever they sit: name, cards in hand, and
  whether they've opened. There's no "last move" line (the side seats have no room for one); the
  table, the discard pile and the pickup banner show what happened
- Turn summaries: under the table, one line per computer turn since the player last discarded,
  in that computer's colour, e.g. "Bianca drew, laid down a set and a run and discarded the 9♥".
  On by default; can be turned off (Settings on Home, or the table's menu)
- Jokers: when a joker's role is ambiguous (which end of a sequence it extends, which suit it
  stands for in a set, or whether the cards form a set or a sequence), the player chooses by
  tapping a preview of each option drawn as real cards (no system action sheet)
- A player who hasn't opened may take the discard if they open with it that same turn (rule in
  [GAME_RULES.md](GAME_RULES.md#drawing)). The app doesn't check this in advance or hint whether
  it's possible: the player may take it, and if they can't open with it (40 points) they can't
  end the turn, so they Undo, which puts the card back
- Error messages (the red box) stay up long enough to read, longer for longer messages (about
  4–10 s), and have an ✕ to dismiss them sooner

## End of the deal

- The results appear after a short pause, so the final play is visible first
- The results can be hidden ("View table") to study the board, and shown again ("Results");
  "Deal again" stays available
- The cards the winner played on their closing turn (sets & runs laid, cards added, the final
  discard) are outlined, and everyone's remaining cards are turned face up

## Computer opponents

- Three difficulties with increasing technique (Easy, Medium, Hard); see [docs/AI.md](docs/AI.md)
- Medium and Hard play like experienced players (Easy stays simple and beatable):
  - Under base rules they try to hold a set of four, so that at the end they have a spare card
    to discard (three-of-a-kind plus a pair can't close in one draw; four-of-a-kind plus a pair
    can). Under the house rule a set or run of four or five is no spare, since the held-back card would
    play on the set or run just laid. They never count on one, and never lay down in a way that leaves
    them without a legal discard (a run of six is fine: it is two runs of three)
  - They avoid discarding cards that could form a set or sequence with cards the next player
    has picked up from the discard pile, more strictly as that player gets closer to closing
  - They rarely keep two identical cards: the spare copy is discarded early, unless the two
    copies could each go into a different set or run
