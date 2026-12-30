import Foundation
import Testing
@testable import ScalaEngine

private func c(_ s: String) -> Card { Card.parse(s)[0] }
private func meld(_ s: String) -> Meld {
    Meld.interpretations(of: Card.parse(s)).max { $0.points < $1.points }!
}

/// A two-player position in the play phase for seat 0.
private func position(hand: String, opened: Bool = false, table: [Meld] = [],
                      turnNumber: Int = 10, stock: [Card]? = nil, discards: [Card]? = nil,
                      rules: RuleOptions = .base) -> GameState {
    let mine = Card.parse(hand)
    let used = Set(mine + table.flatMap(\.cards))
    let rest = Card.fullDeck.filter { !used.contains($0) }
    return GameState(
        players: [.init(hand: mine, hasOpened: opened), .init(hand: Array(rest.prefix(13)))],
        stock: stock ?? Array(rest.dropFirst(14)),
        discardPile: discards ?? [rest[13]],
        table: table, current: 0, phase: .play, turnNumber: turnNumber, rules: rules)
}

@Suite struct GameStateTests {
    @Test(arguments: 2...4) func dealConservesCards(players: Int) {
        let g = GameState.deal(playerCount: players, seed: 1)
        #expect(g.players.allSatisfy { $0.hand.count == 13 })
        #expect(g.discardPile.count == 1)
        #expect(g.stock.count == 108 - 13 * players - 1)
        #expect(allCards(g).sorted() == Card.fullDeck.sorted())
        #expect(g.phase == .draw)
    }

    /// A saved game resumes exactly: same hands, history, and future (the RNG state is kept).
    @Test func gameStateRoundTripsThroughJSON() throws {
        var g = GameState.deal(playerCount: 3, seed: 5)
        var rng = SeededRNG(seed: 1)
        for _ in 0..<9 { try AIDriver.playTurn(&g, policy: MediumPolicy(), rng: &rng) }
        let restored = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(g))
        #expect(restored == g)
        var a = g, b = restored, r1 = rng, r2 = rng
        try AIDriver.playTurn(&a, policy: MediumPolicy(), rng: &r1)
        try AIDriver.playTurn(&b, policy: MediumPolicy(), rng: &r2)
        #expect(a == b)
    }

    @Test func dealIsDeterministic() {
        #expect(GameState.deal(playerCount: 3, seed: 9) == GameState.deal(playerCount: 3, seed: 9))
        #expect(GameState.deal(playerCount: 3, seed: 9) != GameState.deal(playerCount: 3, seed: 10))
    }

    @Test func returningTheDiscardRestoresThePositionBeforeTakingIt() throws {
        // What the app rebuilds for a saved game that lost its Undo (1.0 didn't save it).
        let g = (UInt64(0)..<100).lazy.map { GameState.deal(playerCount: 2, seed: $0) }.first { !$0.canDrawDiscard }!
        let took = try g.applying(.drawDiscard)
        #expect(took.returningDiscard() == g)
        // Only right after taking it: not after a stock draw, nor once something was laid down.
        #expect(try g.applying(.drawStock).returningDiscard() == nil)
        let open = position(hand: "KH KD 9S 9H 9D 2C", discards: Card.parse("KC"))
        let drawn = try GameState(players: open.players, stock: open.stock, discardPile: open.discardPile,
                                  table: [], current: 0, phase: .draw, turnNumber: 10, rules: .base)
            .applying(.drawDiscard)
        #expect(drawn.returningDiscard() != nil)
        let laid = try drawn.applying(.meld([meld("KH KD KC"), meld("9S 9H 9D")]))
        #expect(laid.returningDiscard() == nil)
    }

    @Test func unopenedPlayerWhoCannotOpenWithTheDiscardIsStuckWithIt() throws {
        // A deal whose face-up card doesn't make an opening possible. Taking it is allowed,
        // but then the turn can't end: no discard until opening with it (the app offers Undo).
        let g = (UInt64(0)..<100).lazy.map { GameState.deal(playerCount: 2, seed: $0) }.first { !$0.canDrawDiscard }!
        let took = try g.applying(.drawDiscard)
        #expect(took.mustOpenWith == g.topDiscard)
        #expect(throws: RuleViolation.mustOpenWithDiscardCard(g.topDiscard!)) {
            try took.applying(.discard(took.currentPlayer.hand[0]))
        }
        let next = try g.applying(.drawStock)
        #expect(next.currentPlayer.hand.count == 14)
        #expect(next.phase == .play)
        #expect(throws: RuleViolation.wrongPhase) { try next.applying(.drawStock) }
    }

    @Test func openingNeedsFortyPoints() throws {
        let g = position(hand: "8C 9C JK 5D 5H 5S 2H 3D")
        #expect(throws: RuleViolation.openingTooLow(points: 15)) { try g.applying(.meld([meld("5D 5H 5S")])) }
        // Rules example: Joker-♣9-♣8 (joker = ♣10) + three 5s = 42.
        let opened = try g.applying(.meld([meld("8C 9C JK"), meld("5D 5H 5S")]))
        #expect(opened.currentPlayer.hasOpened)
        #expect(opened.table.count == 2)
        #expect(opened.currentPlayer.hand.sorted() == Card.parse("2H 3D").sorted())
        if case .melded(_, _, let opening) = opened.history.last { #expect(opening) } else { Issue.record() }
    }

    @Test func extendingRequiresOpening() throws {
        let run = meld("5S 6S 7S")
        let unopened = position(hand: "8S 2C 3D", table: [run])
        let ext = Action.extend(meldIndex: 0, card: c("8S"), result: run.adding(c("8S"), at: .high)!)
        #expect(throws: RuleViolation.mustOpenFirst) { try unopened.applying(ext) }
        let opened = position(hand: "8S 2C 3D", opened: true, table: [run])
        let next = try opened.applying(ext)
        #expect(next.table[0].count == 4)
        #expect(opened.tableActions.count == 1)
    }

    @Test func unopenedDiscardRestrictions() throws {
        let g = position(hand: "8S JK 2C KD", table: [meld("5S 6S 7S")])
        #expect(Set(g.legalDiscards) == Set(Card.parse("2C KD")))
        #expect(throws: RuleViolation.cannotDiscardJokerBeforeOpening) { try g.applying(.discard(.joker())) }
        #expect(throws: RuleViolation.cannotDiscardPlayableBeforeOpening(c("8S"))) { try g.applying(.discard(c("8S"))) }
        _ = try g.applying(.discard(c("2C")))
        // Once opened, anything goes.
        #expect(position(hand: "8S JK 2C KD", opened: true, table: [meld("5S 6S 7S")]).legalDiscards.count == 4)
    }

    @Test func discardBansFallBackWhenEverythingIsBanned() throws {
        let g = position(hand: "8S JK", table: [meld("5S 6S 7S")])
        #expect(g.legalDiscards.count == 2)
        _ = try g.applying(.discard(.joker()))
    }

    /// Seat 0 to draw, not yet opened, with `top` on the discard pile.
    private func drawPosition(hand: String, top: String, rules: RuleOptions = .house) -> GameState {
        let mine = Card.parse(hand), topCard = c(top)
        let rest = Card.fullDeck.filter { !mine.contains($0) && $0 != topCard }
        return GameState(players: [.init(hand: mine), .init(hand: Array(rest.prefix(13)))],
                         stock: Array(rest.dropFirst(13)), discardPile: [topCard], table: [],
                         current: 0, phase: .draw, rules: rules)
    }

    @Test func unopenedMayTakeDiscardOnlyToOpenWithIt() throws {
        // K♣ completes K-K-K (30) which, with 9-9-9 (27), opens. Q-Q-Q + 9-9-9 would open anyway.
        let g = drawPosition(hand: "KS KD 9H 9C 9D QH QD QS 2C 5D 7H 4S JC", top: "KC")
        #expect(g.canDrawDiscard)
        var next = try g.applying(.drawDiscard)
        #expect(next.mustOpenWith == c("KC"))
        #expect(throws: RuleViolation.mustOpenWithDiscardCard(c("KC"))) { try next.applying(.discard(c("2C"))) }
        #expect(throws: RuleViolation.mustOpenWithDiscardCard(c("KC"))) {
            try next.applying(.meld([meld("9H 9C 9D"), meld("QH QD QS")]))
        }
        try next.apply(.meld([meld("KS KD KC"), meld("9H 9C 9D")]))
        #expect(next.mustOpenWith == nil)
        try next.apply(.discard(c("2C")))

        // A card that doesn't make an opening possible: computers won't take it.
        let useless = drawPosition(hand: "KS KD 9H 9C 9D QH QD QS 2C 5D 7H 4S JC", top: "3H")
        #expect(!useless.canDrawDiscard)
    }

    @Test func openingWithDiscardMustLeaveACardToDiscard() {
        // K-K-K + 9-9-9 = 57 uses every card: nothing left to discard, and 9-9-9 alone is short.
        let base = RuleOptions(noPlayableDiscards: true, closeWithoutDiscard: false)
        #expect(!drawPosition(hand: "KS KD 9H 9C 9D", top: "KC", rules: base).canDrawDiscard)
        #expect(drawPosition(hand: "KS KD 9H 9C 9D 2C", top: "KC", rules: base).canDrawDiscard)
        // Closing without a discard: laying every card down closes, so taking it is fine.
        #expect(drawPosition(hand: "KS KD 9H 9C 9D", top: "KC").canDrawDiscard)
    }

    @Test func closeWithoutDiscardByLayingDownEverything() throws {
        var g = position(hand: "KC KD KH QS QH QD JC JD JH", rules: .house)
        try g.apply(.meld([meld("KC KD KH"), meld("QS QH QD"), meld("JC JD JH")]))
        #expect(g.winner == 0)
        #expect(g.history.last == .closed(player: 0))
        #expect(throws: RuleViolation.gameOver) { try g.applying(.drawStock) }
    }

    @Test func closeWithoutDiscardByAddingTheLastCard() throws {
        let table = [meld("5S 6S 7S")]
        var g = position(hand: "8S", opened: true, table: table, rules: .house)
        try g.apply(.extend(meldIndex: 0, card: c("8S"), result: meld("5S 6S 7S 8S")))
        #expect(g.winner == 0)
        #expect(g.history.last == .closed(player: 0))
    }

    @Test func withoutTheRuleTheLastCardMustBeDiscarded() throws {
        let rules = RuleOptions(noPlayableDiscards: true, closeWithoutDiscard: false)
        let g = position(hand: "8S", opened: true, table: [meld("5S 6S 7S")], rules: rules)
        #expect(!g.tableActions.contains { if case .extend = $0 { true } else { false } })
        #expect(throws: RuleViolation.mustKeepCardToDiscard) {
            try g.applying(.extend(meldIndex: 0, card: c("8S"), result: meld("5S 6S 7S 8S")))
        }
        var closed = g
        try closed.apply(.discard(c("8S")))   // its discard still closes (house rule, last card)
        #expect(closed.winner == 0)
    }

    @Test func savedRulesWithoutTheNewOptionKeepTheOldRule() throws {
        let old = try JSONDecoder().decode(RuleOptions.self, from: Data(#"{"noPlayableDiscards":true}"#.utf8))
        #expect(old == RuleOptions(noPlayableDiscards: true, closeWithoutDiscard: false))
        let round = try JSONDecoder().decode(RuleOptions.self, from: JSONEncoder().encode(RuleOptions.house))
        #expect(round == .house)
    }

    @Test func solverOpeningCanBeForcedToIncludeACard() {
        let cards = Card.parse("QH QD QS 9H 9C 9D 5S 6S JK")
        let p = MeldSolver.bestOpening(cards, including: c("5S"))!
        #expect(p.melds.contains { $0.cards.contains(c("5S")) })
        #expect(p.meldPoints >= 40)
        #expect(MeldSolver.bestOpening(Card.parse("QH QD QS 9H 9C 9D 2C"), including: c("2C")) == nil)
    }

    @Test func cannotDiscardCardJustTakenFromDiscardPile() throws {
        var g = position(hand: "2C 3D 9H", opened: true, discards: [c("KS")])
        g.phase = .draw
        let next = try g.applying(.drawDiscard)
        #expect(next.takenFromDiscard == c("KS"))
        #expect(throws: RuleViolation.cannotDiscardCardTakenFromDiscard) { try next.applying(.discard(c("KS"))) }
        #expect(!next.view(for: 1).history.isEmpty)
    }

    @Test func canCloseOnFirstTurn() throws {
        // Seat 0's very first turn: meld everything but one card, then discard it to close.
        var g = position(hand: "5S 6S 7S 8S 2C", opened: false, turnNumber: 0)
        #expect(throws: RuleViolation.openingTooLow(points: 26)) { try g.applying(.meld([meld("5S 6S 7S 8S")])) }
        g = position(hand: "KS QS JS 10S 2C", turnNumber: 0)
        try g.apply(.meld([meld("KS QS JS 10S")]))
        #expect(g.currentPlayer.hand == [c("2C")])
        try g.apply(.discard(c("2C")))
        #expect(g.winner == 0)
    }

    @Test func closingWinsTheGame() throws {
        let g = position(hand: "5S 6S 7S 8S 2C", opened: true)
        var next = try g.applying(.meld([meld("5S 6S 7S 8S")]))
        try next.apply(.discard(c("2C")))
        #expect(next.winner == 0)
        #expect(next.history.last == .closed(player: 0))
        #expect(throws: RuleViolation.gameOver) { try next.applying(.drawStock) }
    }

    @Test func meldMustKeepACardEvenWhenOpening() {
        let g = position(hand: "KC KD KH QS QH QD JC JD JH")
        let all = [meld("KC KD KH"), meld("QS QH QD"), meld("JC JD JH")]
        #expect(throws: RuleViolation.mustKeepCardToDiscard) { try g.applying(.meld(all)) }
    }

    @Test func jokerSwap() throws {
        let table = [Meld.run(suit: .spades, start: 6, cards: [.joker()] + Card.parse("7S 8S"))!]
        let g = position(hand: "6S 2C", opened: true, table: table)
        #expect(g.tableActions.contains(.swapJoker(meldIndex: 0, card: c("6S"))))
        let next = try g.applying(.swapJoker(meldIndex: 0, card: c("6S")))
        #expect(next.currentPlayer.hand.contains(.joker()))
        #expect(next.table[0].jokerCount == 0)
        #expect(throws: RuleViolation.mustOpenFirst) {
            try position(hand: "6S 2C", table: table).applying(.swapJoker(meldIndex: 0, card: c("6S")))
        }
    }

    @Test func drawingLastStockCardReshufflesDiscards() throws {
        let rest = Card.fullDeck.filter { !$0.isJoker }
        var g = position(hand: "2C 3D", stock: [rest[40]], discards: Array(rest[30..<35]))
        g.phase = .draw
        let next = try g.applying(.drawStock)
        #expect(next.stock.count == 5)
        #expect(next.discardPile.isEmpty)
        #expect(next.history.last == .reshuffled(cardCount: 5))
        #expect(!next.canDrawDiscard)
    }

    @Test func houseRuleBansPlayableDiscardsAfterOpening() throws {
        let table = [meld("5S 6S 7S")]
        let g = position(hand: "8S JK 2C KD", opened: true, table: table, rules: .house)
        #expect(Set(g.legalDiscards) == Set(Card.parse("2C KD")))
        #expect(throws: RuleViolation.cannotDiscardPlayable(c("8S"))) { try g.applying(.discard(c("8S"))) }
        // Base rules: once opened, anything goes.
        #expect(position(hand: "8S JK 2C KD", opened: true, table: table).legalDiscards.count == 4)
    }

    /// The trap behind the rule: holding a run of six, lay four and keep two that both play on
    /// it — neither could be discarded, so that play is refused.
    @Test func houseRuleRefusesMeldingThatLeavesNoDiscard() throws {
        let g = position(hand: "5H 6H 7H 8H 9H 10H", opened: true, rules: .house)
        #expect(throws: RuleViolation.mustKeepDiscardableCard) { try g.applying(.meld([meld("6H 7H 8H 9H")])) }
        // A card that fits nothing can still be kept to close with.
        let h = position(hand: "5H 6H 7H 8H 2C", opened: true, rules: .house)
        let laid = try h.applying(.meld([meld("5H 6H 7H 8H")]))
        let closed = try laid.applying(.discard(c("2C")))
        #expect(closed.winner == 0)
    }

    /// House rule exception (the user's rule, 2026-12-24): the last card in hand may be discarded
    /// to close even if it plays on the table — lay four of a run of five, close with the fifth.
    @Test func houseRuleLetsTheLastCardCloseEvenIfItPlays() throws {
        let g = position(hand: "5H 6H 7H 8H 9H", opened: true, rules: .house)
        let laid = try g.applying(.meld([meld("5H 6H 7H 8H")]))
        #expect(laid.legalDiscards == [c("9H")])
        #expect(try laid.applying(.discard(c("9H"))).winner == 0)
        // Same with a card added to a meld already on the table.
        let t = position(hand: "8S 9S", opened: true, table: [meld("5S 6S 7S")], rules: .house)
        let added = try t.applying(.extend(meldIndex: 0, card: c("8S"), result: meld("5S 6S 7S 8S")))
        #expect(try added.applying(.discard(c("9S"))).winner == 0)
        // Base rules: allowed as before.
        let base = try position(hand: "5H 6H 7H 8H 9H", opened: true).applying(.meld([meld("5H 6H 7H 8H")]))
        #expect(try base.applying(.discard(c("9H"))).winner == 0)
    }

    /// A position reported as a bug (2026-12-13): the K♣ can't open. Its only run needs the
    /// hand's one joker (J♣ 🃏 K♣ = 30), leaving no other meld: 30 < 40.
    @Test func discardThatCannotReachFortyIsRefused() {
        let hand = Card.parse("AD 5D 4H 6H 6S 7S 8C 8H 9H 9D JC QH JK")
        let k = c("KC")
        #expect(!TurnRules.canOpen(taking: k, hand: hand, rules: .house))
        #expect(MeldSolver.bestOpening(hand + [k]) == nil)
    }

    @Test func houseRuleFallbackWithoutMelding() throws {
        // Every card plays and nothing was laid this turn: any card may go.
        let g = position(hand: "8S 4S", opened: true, table: [meld("5S 6S 7S")], rules: .house)
        #expect(Set(g.legalDiscards) == Set(Card.parse("8S 4S")))
        // Adding either one leaves the other as the last card, which may close though it plays.
        #expect(!g.tableActions.isEmpty)
        let added = try g.applying(.extend(meldIndex: 0, card: c("8S"), result: meld("5S 6S 7S 8S")))
        #expect(try added.applying(.discard(c("4S"))).winner == 0)
        // Adding one of three cards that all play leaves two that both still play: refused.
        let three = position(hand: "8S 4S 9S", opened: true, table: [meld("5S 6S 7S"), meld("9H 9D 9C")],
                             rules: .house)
        #expect(throws: RuleViolation.mustKeepDiscardableCard) {
            try three.applying(.extend(meldIndex: 0, card: c("8S"), result: meld("5S 6S 7S 8S")))
        }
    }

    @Test func savedGamesFromBeforeRuleOptionsLoadAsBaseRules() throws {
        let g = GameState.deal(playerCount: 2, seed: 3)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(g)) as! [String: Any]
        json.removeValue(forKey: "ruleOptions")
        json.removeValue(forKey: "melded")
        let old = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.rules == .base)
        #expect(g.rules == .house)
    }

    @Test func playerViewHidesOpponents() {
        let g = GameState.deal(playerCount: 3, seed: 5)
        let v = g.view(for: 1)
        #expect(v.hand == g.players[1].hand)
        #expect(v.opponents.map(\.seat) == [0, 2])
        #expect(v.opponents.allSatisfy { $0.handCount == 13 })
        #expect(v.stockCount == g.stock.count)
    }

    @Test func randomBotsPlayLegalGamesToCompletion() throws {
        var winners = 0
        for seed in UInt64(0)..<60 {
            var rng = SeededRNG(seed: seed &* 7919)
            // Odd seeds play the house rule, even seeds the base rules.
            var g = GameState.deal(playerCount: Int(seed % 3) + 2, seed: seed,
                                   rules: seed % 2 == 1 ? .house : .base)
            var turns = 0
            while !g.isFinished && turns < 3000 {
                try RandomBot.playTurn(&g, rng: &rng)
                #expect(allCards(g).count == 108)
                #expect(Set(allCards(g)).count == 108)
                turns += 1
            }
            if g.winner != nil { winners += 1 }
        }
        #expect(winners >= 50, "only \(winners)/60 games reached a close")
    }
}

func allCards(_ g: GameState) -> [Card] {
    g.players.flatMap(\.hand) + g.stock + g.discardPile + g.table.flatMap(\.cards)
}

/// Plays sensible-but-random legal turns; also a smoke test that rules never deadlock a player.
enum RandomBot {
    static func playTurn(_ g: inout GameState, rng: inout SeededRNG) throws {
        try g.apply(g.canDrawDiscard && Bool.random(using: &rng) ? .drawDiscard : .drawStock)
        guard !g.isFinished else { return }

        let hand = g.currentPlayer.hand
        if let must = g.mustOpenWith {
            try g.apply(.meld(TurnRules.opening(using: must, hand: hand, table: g.table, rules: g.rules)!))
        }
        var melds = g.currentPlayer.hasOpened
            ? MeldSolver.solve(hand).melds
            : MeldSolver.bestOpening(hand)?.melds ?? []
        // Drop melds until the hand keeps enough cards (and an opening still reaches 40).
        while !melds.isEmpty {
            if let next = try? g.applying(.meld(melds)) { g = next; break }
            melds.removeLast()
        }
        for _ in 0..<3 where !g.isFinished {
            guard let action = g.tableActions.randomElement(using: &rng) else { break }
            try g.apply(action)
        }
        if g.isFinished { return }   // laid down the last card: closed without a discard
        try g.apply(.discard(g.legalDiscards.randomElement(using: &rng)!))
    }
}
