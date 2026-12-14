/// Full (omniscient) state of a single deal. A value type: every transition produces a new
/// state, so the AI can branch and roll out hypothetical futures freely.
///
/// Players see the game through `PlayerView`, which hides other hands and the stock order.
public struct GameState: Sendable, Hashable, Codable {
    public struct Player: Sendable, Hashable, Codable {
        public internal(set) var hand: [Card]
        public internal(set) var hasOpened: Bool
        public internal(set) var turnsTaken: Int

        public init(hand: [Card], hasOpened: Bool = false, turnsTaken: Int = 0) {
            self.hand = hand
            self.hasOpened = hasOpened
            self.turnsTaken = turnsTaken
        }
    }

    public enum Phase: Sendable, Hashable, Codable {
        /// The current player must draw.
        case draw
        /// The current player has drawn and may meld / extend / swap jokers, then must discard.
        case play
        /// The deal is over. `winner` is nil only if the game stalled with no cards to draw.
        case finished(winner: Int?)
    }

    public internal(set) var players: [Player]
    /// Face-down stock; `last` is the top card.
    public internal(set) var stock: [Card]
    /// Face-up discard pile; `last` is the top card.
    public internal(set) var discardPile: [Card]
    /// Melds on the table. Indices are stable: melds are only appended or extended in place.
    public internal(set) var table: [Meld]
    public internal(set) var current: Int
    public internal(set) var phase: Phase
    /// Turns completed so far, across all players.
    public internal(set) var turnNumber = 0
    /// Public record of everything that happened, for card counting and opponent modelling.
    public internal(set) var history: [Event] = []

    /// The card taken from the discard pile this turn, if any (it may not be discarded again).
    public internal(set) var takenFromDiscard: Card?
    /// Whether the current player has melded, extended or swapped this turn.
    public internal(set) var meldedThisTurn: Bool {
        get { melded ?? false }
        set { melded = newValue }
    }
    private var melded: Bool?
    /// Stored optional so games saved before rule options existed decode (as base rules).
    private var ruleOptions: RuleOptions?
    public var rules: RuleOptions { ruleOptions ?? .base }
    var rng: SeededRNG

    public var playerCount: Int { players.count }
    public var currentPlayer: Player { players[current] }
    public var topDiscard: Card? { discardPile.last }
    public var isFinished: Bool { if case .finished = phase { true } else { false } }
    public var winner: Int? { if case .finished(let w) = phase { w } else { nil } }

    /// Penalty value of a player's hand (Ace 11, Joker 25) — the loser-side score.
    public func handValue(of player: Int) -> Int {
        players[player].hand.reduce(0) { $0 + $1.handValue }
    }

    /// Shuffles a fresh double deck, deals 13 to each player and flips the first discard.
    public static func deal(playerCount: Int, seed: UInt64, firstPlayer: Int = 0,
                            rules: RuleOptions = .house) -> GameState {
        precondition((2...4).contains(playerCount), "2–4 players supported")
        precondition((0..<playerCount).contains(firstPlayer))
        var rng = SeededRNG(seed: seed)
        var deck = Card.fullDeck.shuffled(using: &rng)
        var hands = Array(repeating: [Card](), count: playerCount)
        for _ in 0..<Rules.handSize {
            for p in 0..<playerCount {
                hands[(firstPlayer + p) % playerCount].append(deck.removeLast())
            }
        }
        let first = deck.removeLast()
        return GameState(
            players: hands.map { Player(hand: $0.sorted()) },
            stock: deck,
            discardPile: [first],
            table: [],
            current: firstPlayer,
            phase: .draw,
            rules: rules,
            rng: rng)
    }

    /// Builds an arbitrary position (for tests, puzzles and AI determinization).
    public init(players: [Player], stock: [Card], discardPile: [Card], table: [Meld],
                current: Int, phase: Phase, turnNumber: Int = 0, seed: UInt64 = 0,
                rules: RuleOptions = .house) {
        self.init(players: players, stock: stock, discardPile: discardPile, table: table,
                  current: current, phase: phase, rules: rules, rng: SeededRNG(seed: seed))
        self.turnNumber = turnNumber
    }

    init(players: [Player], stock: [Card], discardPile: [Card], table: [Meld],
         current: Int, phase: Phase, rules: RuleOptions, rng: SeededRNG) {
        self.ruleOptions = rules
        self.players = players
        self.stock = stock
        self.discardPile = discardPile
        self.table = table
        self.current = current
        self.phase = phase
        self.rng = rng
    }
}

/// A move. Drawing starts a turn, discarding ends it; melding actions happen in between.
public enum Action: Sendable, Hashable, CustomStringConvertible {
    case drawStock
    case drawDiscard
    /// Lay new melds from hand. If the player hasn't opened, they must total ≥ 40 points.
    case meld([Meld])
    /// Add `card` from hand to table meld `meldIndex`, producing `result` (one of
    /// `table[meldIndex].additions(of: card)`; this pins down run end / joker suit).
    case extend(meldIndex: Int, card: Card, result: Meld)
    /// Replace the joker in table meld `meldIndex` that stands for `card`; the joker goes to hand.
    case swapJoker(meldIndex: Int, card: Card)
    case discard(Card)

    public var description: String {
        switch self {
        case .drawStock: "draw from stock"
        case .drawDiscard: "draw from discard"
        case .meld(let ms): "lay down \(ms.map(\.description).joined(separator: " "))"
        case .extend(let i, let c, let r): "add \(c) to table #\(i) → \(r)"
        case .swapJoker(let i, let c): "swap \(c) for the joker in table #\(i)"
        case .discard(let c): "discard \(c)"
        }
    }
}

/// Public events. Stock draws don't reveal the card.
public enum Event: Sendable, Hashable, Codable {
    case drewStock(player: Int)
    case drewDiscard(player: Int, card: Card)
    case melded(player: Int, melds: [Meld], opening: Bool)
    case extended(player: Int, meldIndex: Int, card: Card)
    case swappedJoker(player: Int, meldIndex: Int, card: Card, joker: Card)
    case discarded(player: Int, card: Card)
    /// The stock ran out and the discard pile was shuffled into a new stock.
    case reshuffled(cardCount: Int)
    case closed(player: Int)
}

public enum RuleViolation: Error, Sendable, Hashable, CustomStringConvertible {
    case gameOver
    case wrongPhase
    case cardNotInHand(Card)
    case duplicateCard(Card)
    case discardPileEmpty
    case mustOpenBeforeDrawingDiscard
    /// An unopened player took this card from the discard pile and must use it in their opening.
    case mustOpenWithDiscardCard(Card)
    case mustOpenFirst
    case openingTooLow(points: Int)
    case emptyMeld
    case noSuchMeld(Int)
    case illegalExtension
    case noJokerFor(Card)
    case mustKeepCardToDiscard
    case cannotDiscardJokerBeforeOpening
    case cannotDiscardPlayableBeforeOpening(Card)
    /// House rule (`RuleOptions.noPlayableDiscards`).
    case cannotDiscardPlayable(Card)
    /// House rule: a melding action must leave a card that may be discarded.
    case mustKeepDiscardableCard
    case cannotDiscardCardTakenFromDiscard

    public var description: String {
        switch self {
        case .gameOver: "the game is over"
        case .wrongPhase: "not allowed in this phase of the turn"
        case .cardNotInHand(let c): "\(c) is not in hand"
        case .duplicateCard(let c): "\(c) used twice"
        case .discardPileEmpty: "the discard pile is empty"
        case .mustOpenBeforeDrawingDiscard: "before opening, you can only take the discard if you open with it this turn"
        case .mustOpenWithDiscardCard(let c): "you took \(c) from the discard pile, so you must open with it this turn"
        case .mustOpenFirst: "must open before extending or swapping on the table"
        case .openingTooLow(let p): "opening is \(p) points; need \(Rules.openingMinimum)"
        case .emptyMeld: "no sets or runs given"
        case .noSuchMeld(let i): "no set or run #\(i) on the table"
        case .illegalExtension: "that card can't be added there"
        case .noJokerFor(let c): "no joker in that set or run stands for \(c)"
        case .mustKeepCardToDiscard: "must keep a card to discard"
        case .cannotDiscardJokerBeforeOpening: "can't discard a joker before opening"
        case .cannotDiscardPlayableBeforeOpening(let c): "can't discard \(c): it plays on the table and you haven't opened"
        case .cannotDiscardPlayable(let c): "can't discard \(c): it plays on the table"
        case .mustKeepDiscardableCard: "keep a card you can discard: every card left would play on the table"
        case .cannotDiscardCardTakenFromDiscard: "can't discard the card just taken from the discard pile"
        }
    }
}
