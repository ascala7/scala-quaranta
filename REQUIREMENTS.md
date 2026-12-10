- App has a welcome splash page with a generic logo
- Starting a game:
  - User can start a game with 2-4 players (other players must be computers)
  - User can select computer difficulty as easy medium hard
- The layout of the actual table in game should look similar but does not have to exactly looks like assets/examples/example-layout.png
- Hand management:
  - The hand is dealt sorted by number, then suit (aces first, jokers last); this is the
    default sort
  - The player can reorder their hand by dragging cards left/right. While dragging, the card
    keeps its place in the fan's stacking order (it slides behind cards to its right and in
    front of cards to its left), so the corners of the other cards stay visible; the dragged
    card is raised and highlighted
  - The hand can also be sorted by suit or by number; newly drawn cards are added at the right end
- Card movements are animated so play is easy to follow: drawing, melding, adding to melds,
  joker swaps and discarding — for the player and the computer opponents alike
- Jokers: when a joker's role is ambiguous (which end of a sequence it extends, which suit it
  stands for in a set, or whether the cards form a set or a sequence), the player chooses by
  tapping a preview of each option drawn as real cards (no system action sheet)
- When a computer takes the discard, the player is told clearly (a banner showing the card and
  who took it, a pause long enough to read it, and a note under that computer's seat)
- Melds on the table show who laid them: grouped by player, labelled and colour-coded to match
  that player's seat
- Computer opponents get random Italian names each game
- A player who hasn't opened may take the discard if they open with it that same turn (rule in
  [GAME_RULES.md](GAME_RULES.md#drawing)); the discard pile is highlighted only when that's possible
- Computer opponents play like experienced players (Medium and Hard; Easy stays simple and beatable):
  - They try to hold a set of four, so that at the end they have a spare card to discard
    (three-of-a-kind plus a pair can't close in one draw; four-of-a-kind plus a pair can)
  - They avoid discarding cards that could form a set or sequence with cards the next player
    has picked up from the discard pile, more strictly as that player gets closer to closing
  - They rarely keep two identical cards: the spare copy is discarded early, unless the two
    copies could each go into a different meld
- When the deal ends, the player can see how it was won:
  - The results appear after a short pause, so the final play is visible first
  - The results can be hidden ("View table") to study the board, and shown again ("Results");
    "Deal again" stays available
  - The cards the winner played on their closing turn (melds laid, cards added, the final
    discard) are outlined, and everyone's remaining cards are turned face up
