/// Legality checks that only need public information plus one player's own hand, shared by
/// `GameState` (enforcement) and `PlayerView` (AI planning).
public enum TurnRules {
    /// Cards that may legally be discarded. Before opening, jokers and cards that would extend a
    /// table meld are banned (with `noPlayableDiscards`, playable cards are banned after opening
    /// too — except the last card in hand, whose discard closes and wins); the card just taken
    /// from the discard pile is always banned. If those bans would leave no legal discard, any
    /// card may be discarded — unless the player melded this turn (`melded`) under
    /// `noPlayableDiscards`, which the melding rules prevent.
    public static func legalDiscards(hand: [Card], hasOpened: Bool, table: [Meld],
                                     takenFromDiscard: Card?, rules: RuleOptions,
                                     melded: Bool = false) -> [Card] {
        let allowed = strictlyLegalDiscards(hand: hand, hasOpened: hasOpened, table: table,
                                            takenFromDiscard: takenFromDiscard, rules: rules)
        return allowed.isEmpty && !(melded && rules.noPlayableDiscards) ? hand : allowed
    }

    /// The discards no ban rules out (no fallback).
    static func strictlyLegalDiscards(hand: [Card], hasOpened: Bool, table: [Meld],
                                      takenFromDiscard: Card?, rules: RuleOptions) -> [Card] {
        hand.filter {
            discardViolation($0, hasOpened: hasOpened, table: table, takenFromDiscard: takenFromDiscard,
                             rules: rules, closing: hand.count == 1) == nil
        }
    }

    /// `closing`: `card` is the last card in hand, so discarding it wins. The house rule lets a
    /// playable card go then (the user's rule, 2026-12-24); the other bans still apply.
    static func discardViolation(_ card: Card, hasOpened: Bool, table: [Meld],
                                 takenFromDiscard: Card?, rules: RuleOptions,
                                 closing: Bool = false) -> RuleViolation? {
        if card == takenFromDiscard { return .cannotDiscardCardTakenFromDiscard }
        if hasOpened {
            guard rules.noPlayableDiscards, !closing, table.contains(where: { $0.accepts(card) }) else { return nil }
            return .cannotDiscardPlayable(card)
        }
        if card.isJoker { return .cannotDiscardJokerBeforeOpening }
        if table.contains(where: { $0.accepts(card) }) { return .cannotDiscardPlayableBeforeOpening(card) }
        return nil
    }

    /// Whether `card` may end a turn in which the player melded: always under the base rules'
    /// fallback, strictly under the house rule — where a playable card may still go if it's the
    /// last one in hand (`closing`).
    static func canDiscardAfterMelding(_ card: Card, table: [Meld], takenFromDiscard: Card?,
                                       rules: RuleOptions, closing: Bool = false) -> Bool {
        discardViolation(card, hasOpened: true, table: table, takenFromDiscard: takenFromDiscard,
                         rules: rules, closing: closing) == nil
    }

    /// An opening that uses `card` and still leaves a card to discard, if `hand` (which includes
    /// `card`) has one. Before opening, the discard-pile card may be taken only to open with it.
    /// Under `noPlayableDiscards` the card left to discard must not play on the table (`table`
    /// plus the opening).
    public static func opening(using card: Card, hand: [Card], table: [Meld] = [],
                               rules: RuleOptions = .base) -> [Meld]? {
        func discardable(_ melds: [Meld], leaving rest: [Card]) -> Bool {
            !rules.noPlayableDiscards || rest.contains {
                $0 != card && canDiscardAfterMelding($0, table: table + melds, takenFromDiscard: card, rules: rules,
                                                     closing: rest.count == 1)
            }
        }
        if let p = MeldSolver.bestOpening(hand, including: card) {
            // Laying everything closes, which needs no discard when the rule allows it.
            if p.deadwood.isEmpty ? rules.closeWithoutDiscard : discardable(p.melds, leaving: p.deadwood) {
                return p.melds
            }
        }
        // Hold one other card back to discard.
        var tried = Set<Face?>()
        for d in hand where d != card && tried.insert(d.face).inserted {
            var rest = hand
            rest.remove(at: rest.firstIndex(of: d)!)
            if let q = MeldSolver.bestOpening(rest, including: card), discardable(q.melds, leaving: q.deadwood + [d]) {
                return q.melds
            }
        }
        return nil
    }

    /// Whether a player who hasn't opened may take `top` from the discard pile.
    public static func canOpen(taking top: Card, hand: [Card], table: [Meld] = [],
                               rules: RuleOptions = .base) -> Bool {
        opening(using: top, hand: hand + [top], table: table, rules: rules) != nil
    }

    /// Fewest cards a player may hold after a melding action: one, to discard (or close with) —
    /// none when closing without a discard is allowed (melding the last card wins).
    public static func minimumHandAfterMelding(_ rules: RuleOptions) -> Int {
        rules.closeWithoutDiscard ? 0 : 1
    }

    /// Every legal `.extend` action for this hand.
    public static func extensions(hand: [Card], table: [Meld]) -> [Action] {
        table.indices.flatMap { i in
            hand.flatMap { card in
                table[i].additions(of: card).map { Action.extend(meldIndex: i, card: card, result: $0) }
            }
        }
    }

    /// Every legal `.swapJoker` action for this hand.
    public static func jokerSwaps(hand: [Card], table: [Meld]) -> [Action] {
        table.indices.flatMap { i in
            hand.filter { table[i].replacingJoker(with: $0) != nil }
                .map { Action.swapJoker(meldIndex: i, card: $0) }
        }
    }
}

extension GameState {
    // MARK: - Queries

    public var legalDiscards: [Card] {
        guard phase == .play else { return [] }
        return TurnRules.legalDiscards(hand: currentPlayer.hand, hasOpened: currentPlayer.hasOpened,
                                       table: table, takenFromDiscard: takenFromDiscard, rules: rules,
                                       melded: meldedThisTurn)
    }

    /// Whether taking the discard can lead to a legal turn: always once opened; before opening,
    /// only if an opening with it is possible. Computer players take it only then. The engine
    /// itself lets anyone take it (see `drawDiscard`): an unopened player who can't open with it
    /// is left with no legal move, and the app's Undo gives the card back.
    public var canDrawDiscard: Bool {
        guard phase == .draw, let top = topDiscard else { return false }
        return currentPlayer.hasOpened
            || TurnRules.canOpen(taking: top, hand: currentPlayer.hand, table: table, rules: rules)
    }

    /// The card an unopened player took from the discard pile: they must open with it this turn.
    public var mustOpenWith: Card? { currentPlayer.hasOpened ? nil : takenFromDiscard }

    /// The position before the current player took the discard, if that was the last thing that
    /// happened (nothing laid down since): the card goes back on the pile and they draw again.
    /// What the app's Undo does; this rebuilds it for a saved game that has no undo history.
    public func returningDiscard() -> GameState? {
        guard phase == .play, let card = takenFromDiscard,
              case .drewDiscard(let player, let taken)? = history.last, player == current, taken == card,
              let i = players[current].hand.lastIndex(of: card) else { return nil }
        var s = self
        s.players[current].hand.remove(at: i)
        s.discardPile.append(card)
        s.takenFromDiscard = nil
        s.history.removeLast()
        s.phase = .draw
        return s
    }

    /// Legal `.extend` and `.swapJoker` actions right now (new melds are open-ended and are
    /// produced by the solver instead).
    public var tableActions: [Action] {
        guard phase == .play, currentPlayer.hasOpened else { return [] }
        let keep = TurnRules.minimumHandAfterMelding(rules)
        let ext = currentPlayer.hand.count > keep
            ? TurnRules.extensions(hand: currentPlayer.hand, table: table) : []
        let all = ext + TurnRules.jokerSwaps(hand: currentPlayer.hand, table: table)
        // The house rule can forbid one that would leave nothing to discard.
        return rules.noPlayableDiscards ? all.filter(isLegal) : all
    }

    public func isLegal(_ action: Action) -> Bool {
        (try? applying(action)) != nil
    }

    // MARK: - Transitions

    public func applying(_ action: Action) throws(RuleViolation) -> GameState {
        var next = self
        try next.apply(action)
        return next
    }

    public mutating func apply(_ action: Action) throws(RuleViolation) {
        if isFinished { throw .gameOver }
        switch action {
        case .drawStock: try drawStock()
        case .drawDiscard: try drawDiscard()
        case .meld(let melds): try meld(melds)
        case .extend(let i, let card, let result): try extend(i, card, result)
        case .swapJoker(let i, let card): try swapJoker(i, card)
        case .discard(let card): try discard(card)
        }
    }

    private mutating func drawStock() throws(RuleViolation) {
        guard phase == .draw else { throw .wrongPhase }
        if stock.isEmpty { reshuffleDiscards() }
        guard let card = stock.popLast() else {
            phase = .finished(winner: nil)   // nothing left anywhere to draw
            return
        }
        players[current].hand.append(card)
        history.append(.drewStock(player: current))
        // Drawing the last stock card turns the discard pile into the new stock at once;
        // this player's discard then starts a fresh pile.
        if stock.isEmpty { reshuffleDiscards() }
        phase = .play
    }

    private mutating func reshuffleDiscards() {
        guard !discardPile.isEmpty else { return }
        stock = discardPile.shuffled(using: &rng)
        discardPile = []
        history.append(.reshuffled(cardCount: stock.count))
    }

    private mutating func drawDiscard() throws(RuleViolation) {
        guard phase == .draw else { throw .wrongPhase }
        // Before opening the card must be used to open this turn — enforced when melding and
        // discarding (`mustOpenWith`), not here: players find out for themselves (and undo).
        guard topDiscard != nil else { throw .discardPileEmpty }
        let card = discardPile.removeLast()
        players[current].hand.append(card)
        takenFromDiscard = card
        history.append(.drewDiscard(player: current, card: card))
        phase = .play
    }

    private mutating func meld(_ melds: [Meld]) throws(RuleViolation) {
        guard phase == .play else { throw .wrongPhase }
        guard !melds.isEmpty else { throw .emptyMeld }
        let opening = !currentPlayer.hasOpened
        if opening {
            let points = melds.reduce(0) { $0 + $1.points }
            guard points >= Rules.openingMinimum else { throw .openingTooLow(points: points) }
            if let taken = takenFromDiscard, !melds.contains(where: { $0.cards.contains(taken) }) {
                throw .mustOpenWithDiscardCard(taken)
            }
        }
        let before = self
        try removeFromHand(melds.flatMap(\.cards),
                           keeping: TurnRules.minimumHandAfterMelding(rules))
        players[current].hasOpened = true
        table += melds
        try keepDiscard(or: before)
        history.append(.melded(player: current, melds: melds, opening: opening))
        closeIfHandEmpty()
    }

    private mutating func extend(_ i: Int, _ card: Card, _ result: Meld) throws(RuleViolation) {
        guard phase == .play else { throw .wrongPhase }
        guard currentPlayer.hasOpened else { throw .mustOpenFirst }
        guard table.indices.contains(i) else { throw .noSuchMeld(i) }
        guard table[i].additions(of: card).contains(result) else { throw .illegalExtension }
        let before = self
        try removeFromHand([card], keeping: TurnRules.minimumHandAfterMelding(rules))
        table[i] = result
        try keepDiscard(or: before)
        history.append(.extended(player: current, meldIndex: i, card: card))
        closeIfHandEmpty()
    }

    /// Melding the last card (allowed by `closeWithoutDiscard`) closes: the player wins with no
    /// discard.
    private mutating func closeIfHandEmpty() {
        guard currentPlayer.hand.isEmpty else { return }
        takenFromDiscard = nil
        history.append(.closed(player: current))
        phase = .finished(winner: current)
    }

    private mutating func swapJoker(_ i: Int, _ card: Card) throws(RuleViolation) {
        guard phase == .play else { throw .wrongPhase }
        guard currentPlayer.hasOpened else { throw .mustOpenFirst }
        guard table.indices.contains(i) else { throw .noSuchMeld(i) }
        guard let (meld, joker) = table[i].replacingJoker(with: card) else { throw .noJokerFor(card) }
        let before = self
        try removeFromHand([card], keeping: 0)
        players[current].hand.append(joker)
        table[i] = meld
        try keepDiscard(or: before)
        history.append(.swappedJoker(player: current, meldIndex: i, card: card, joker: joker))
    }

    private mutating func discard(_ card: Card) throws(RuleViolation) {
        guard phase == .play else { throw .wrongPhase }
        let hand = currentPlayer.hand
        guard hand.contains(card) else { throw .cardNotInHand(card) }
        if let taken = mustOpenWith { throw .mustOpenWithDiscardCard(taken) }
        guard legalDiscards.contains(card) else {
            throw TurnRules.discardViolation(card, hasOpened: currentPlayer.hasOpened, table: table,
                                             takenFromDiscard: takenFromDiscard, rules: rules,
                                             closing: hand.count == 1) ?? .wrongPhase
        }
        try removeFromHand([card], keeping: 0)
        discardPile.append(card)
        history.append(.discarded(player: current, card: card))
        takenFromDiscard = nil
        meldedThisTurn = false

        if currentPlayer.hand.isEmpty {
            history.append(.closed(player: current))
            phase = .finished(winner: current)
            return
        }
        players[current].turnsTaken += 1
        turnNumber += 1
        current = (current + 1) % playerCount
        phase = .draw
    }

    /// Under `noPlayableDiscards`, a melding action must leave a card that may be discarded;
    /// otherwise it is undone (`self = before`) and rejected. A single card left always may
    /// (discarding it closes), playable or not, unless it was just taken from the discard pile.
    private mutating func keepDiscard(or before: GameState) throws(RuleViolation) {
        meldedThisTurn = true
        // An empty hand has closed: there's nothing left to discard.
        guard rules.noPlayableDiscards, !currentPlayer.hand.isEmpty else { return }
        let closing = currentPlayer.hand.count == 1
        let ok = currentPlayer.hand.contains {
            TurnRules.canDiscardAfterMelding($0, table: table, takenFromDiscard: takenFromDiscard, rules: rules,
                                             closing: closing)
        }
        if !ok {
            self = before
            throw .mustKeepDiscardableCard
        }
    }

    /// Removes `cards` from the current hand, requiring each to be present once and at least
    /// `keeping` cards to remain. Leaves the hand untouched on failure.
    private mutating func removeFromHand(_ cards: [Card], keeping: Int) throws(RuleViolation) {
        var hand = currentPlayer.hand
        var seen = Set<Card>()
        for c in cards {
            guard seen.insert(c).inserted else { throw .duplicateCard(c) }
            guard let i = hand.firstIndex(of: c) else { throw .cardNotInHand(c) }
            hand.remove(at: i)
        }
        guard hand.count >= keeping else { throw .mustKeepCardToDiscard }
        players[current].hand = hand
    }
}

// MARK: - Player view (hidden information)

/// What one player can legitimately know. AI policies decide from this, never from the full
/// `GameState`, so they can't peek at other hands or the stock order.
public struct PlayerView: Sendable, Hashable {
    public struct Opponent: Sendable, Hashable {
        public let seat: Int
        public let handCount: Int
        public let hasOpened: Bool
    }

    public let seat: Int
    public let hand: [Card]
    public let hasOpened: Bool
    public let opponents: [Opponent]
    public let table: [Meld]
    public let discardPile: [Card]
    public let stockCount: Int
    public let current: Int
    public let phase: GameState.Phase
    public let turnNumber: Int
    public let takenFromDiscard: Card?
    public let history: [Event]
    public let rules: RuleOptions
    /// Whether this player has already melded this turn (see `RuleOptions.noPlayableDiscards`).
    public let meldedThisTurn: Bool

    public var topDiscard: Card? { discardPile.last }
    public var isMyTurn: Bool { current == seat }

    /// Same rule as `GameState.canDrawDiscard`, from this player's point of view.
    public var canDrawDiscard: Bool {
        guard phase == .draw, isMyTurn, let top = topDiscard else { return false }
        return hasOpened || TurnRules.canOpen(taking: top, hand: hand, table: table, rules: rules)
    }

    /// The discard-pile card this (unopened) player took and must open with this turn.
    public var mustOpenWith: Card? { hasOpened ? nil : takenFromDiscard }

    public var legalDiscards: [Card] {
        TurnRules.legalDiscards(hand: hand, hasOpened: hasOpened, table: table, takenFromDiscard: takenFromDiscard,
                                rules: rules, melded: meldedThisTurn)
    }
}

extension GameState {
    public func view(for seat: Int) -> PlayerView {
        PlayerView(
            seat: seat,
            hand: players[seat].hand,
            hasOpened: players[seat].hasOpened,
            opponents: players.indices.filter { $0 != seat }.map {
                .init(seat: $0, handCount: players[$0].hand.count, hasOpened: players[$0].hasOpened)
            },
            table: table,
            discardPile: discardPile,
            stockCount: stock.count,
            current: current,
            phase: phase,
            turnNumber: turnNumber,
            takenFromDiscard: current == seat ? takenFromDiscard : nil,
            history: history,
            rules: rules,
            meldedThisTurn: current == seat && meldedThisTurn)
    }
}
