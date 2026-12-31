import Testing
@testable import ScalaEngine

/// Plays one full deal; seat i uses policies[i]. Returns the winner (nil on stall/turn cap).
func playGame(_ policies: [any TurnPolicy], seed: UInt64, firstPlayer: Int? = nil, maxTurns: Int = 600,
              onDecision: ((Int, Decision) -> Void)? = nil) throws -> (winner: Int?, turns: Int) {
    let first = firstPlayer ?? Int(seed % UInt64(policies.count))
    var g = GameState.deal(playerCount: policies.count, seed: seed, firstPlayer: first, rules: Environment.rules)
    var rng = SeededRNG(seed: seed ^ 0xA11CE)
    var turns = 0
    while !g.isFinished, turns < maxTurns {
        let seat = g.current
        let decisions = try AIDriver.playTurn(&g, policy: policies[seat], rng: &rng)
        decisions.forEach { onDecision?(seat, $0) }
        #expect(Set(allCards(g)).count == 108)
        turns += 1
    }
    return (g.winner, turns)
}

/// Head-to-head over `games` 2-player deals. Each deal is played twice with seats swapped
/// (same cards, A moves first once and B once), cancelling deal luck and first-move advantage.
func matchup(_ a: any TurnPolicy, _ b: any TurnPolicy, games: Int, seed: UInt64 = 1) throws -> (wins: Int, decided: Int) {
    var wins = 0, decided = 0
    for i in 0..<games {
        let swap = i % 2 == 1
        let result = try playGame(swap ? [b, a] : [a, b], seed: seed &+ UInt64(i / 2), firstPlayer: 0)
        guard let w = result.winner else { continue }
        decided += 1
        if (w == 0) != swap { wins += 1 }
    }
    return (wins, decided)
}

@Suite struct AITests {
    @Test func knowledgeAccountsForEveryCard() throws {
        var g = GameState.deal(playerCount: 3, seed: 11)
        var rng = SeededRNG(seed: 3)
        let greedy = GreedyPolicy()
        for _ in 0..<30 where !g.isFinished {
            try AIDriver.playTurn(&g, policy: greedy, rng: &rng)
            for seat in 0..<3 {
                let v = g.view(for: seat)
                let k = Knowledge(v)
                let hiddenOpp = v.opponents.reduce(0) { $0 + $1.handCount - (k.known[$1.seat]?.count ?? 0) }
                #expect(k.unseen.count == v.stockCount + hiddenOpp)
                // Known opponent cards really are in their hands.
                for (s, cards) in k.known { #expect(cards.allSatisfy(g.players[s].hand.contains)) }
                // Determinizations conserve the deck.
                let world = HardPolicy.determinize(v, knowledge: k, rng: &rng)
                #expect(allCards(world).sorted() == Card.fullDeck.sorted())
                #expect(world.players[seat].hand == g.players[seat].hand)
            }
        }
    }

    @Test func plannerFindsTheClose() {
        let table = [Meld.interpretations(of: Card.parse("5S 6S 7S"))[0]]
        let g = GameState(players: [.init(hand: Card.parse("8S 9C 9D 9H KD"), hasOpened: true),
                                    .init(hand: Card.parse("2C 3C"))],
                          stock: Card.parse("4D 4H"), discardPile: Card.parse("JD"), table: table,
                          current: 0, phase: .play, turnNumber: 5)
        var rng = SeededRNG(seed: 1)
        for policy in Difficulty.allCases.map({ $0.makePolicy() }) {
            let d = policy.play(g.view(for: 0), rng: &rng)
            var s = g
            for a in d.actions { try? s.apply(a) }
            #expect(s.winner == 0, "\(policy.name): \(d.trace)")
        }
    }

    /// 9-9-9 plus the 8♠ on the 5-6-7♠ run empties the hand: every tier closes with no discard
    /// when the rule allows it. When it doesn't, it closes by discarding its last card instead.
    @Test func everyTierClosesWithoutDiscarding() {
        let table = [Meld.interpretations(of: Card.parse("5S 6S 7S"))[0]]
        for rules in [RuleOptions.house, RuleOptions(noPlayableDiscards: true, closeWithoutDiscard: false)] {
            let g = GameState(players: [.init(hand: Card.parse("8S 9C 9D 9H"), hasOpened: true),
                                        .init(hand: Card.parse("2C 3C"))],
                              stock: Card.parse("4D 4H"), discardPile: Card.parse("JD"), table: table,
                              current: 0, phase: .play, turnNumber: 5, rules: rules)
            var rng = SeededRNG(seed: 1)
            for policy in Difficulty.allCases.map({ $0.makePolicy() }) {
                let d = policy.play(g.view(for: 0), rng: &rng)
                var s = g
                for a in d.actions { try? s.apply(a) }
                let discarded = d.actions.contains { if case .discard = $0 { true } else { false } }
                if rules.closeWithoutDiscard {
                    #expect(s.winner == 0 && !discarded, "\(policy.name): \(d.trace)")
                } else {
                    #expect(s.winner == 0 && discarded, "\(policy.name): \(d.trace)")
                }
            }
        }
    }

    @Test func mediumAvoidsFeedingTheNextPlayer() {
        // The next player (opened) took 9♣ from the discard pile earlier, so they're likely
        // collecting 9s. All my loose cards are otherwise equal; Medium should keep the 9♥.
        var g = GameState(players: [.init(hand: Card.parse("2C KD 9H"), hasOpened: true),
                                    .init(hand: Card.parse("9C 3D 4S"), hasOpened: true)],
                          stock: Card.parse("4C 4H"), discardPile: Card.parse("JD"), table: [],
                          current: 0, phase: .play, turnNumber: 5)
        g.history = [.drewDiscard(player: 1, card: Card.parse("9C")[0])]
        var rng = SeededRNG(seed: 1)
        let d = MediumPolicy().play(g.view(for: 0), rng: &rng)
        #expect(d.actions.last != .discard(Card.parse("9H")[0]), "\(d.trace)")
    }

    @Test(arguments: Difficulty.allCases)
    func everyTierPlaysLegalGames(difficulty: Difficulty) throws {
        let policy: any TurnPolicy = difficulty == .hard
            ? HardPolicy(samples: 3, candidates: 2, horizonRounds: 1) : difficulty.makePolicy()
        for seed in UInt64(0)..<(difficulty == .hard ? 2 : 8) {
            let players = Int(seed % 3) + 2
            let others = (1..<players).map { _ in GreedyPolicy() as any TurnPolicy }
            var traced = 0
            let r = try playGame([policy] + others, seed: seed) { seat, d in
                if seat == 0 { traced += d.trace.isEmpty ? 0 : 1 }
            }
            #expect(r.winner != nil)
            #expect(traced > 0)
        }
    }

    // Tier ordering on fixed seeds (deterministic, so these can't flake). Thresholds sit well
    // below measured release-build rates: Medium 65% vs Easy, Hard 56% vs Medium.
    @Test func mediumBeatsEasy() throws {
        let r = try matchup(MediumPolicy(), EasyPolicy(), games: 80)
        #expect(Double(r.wins) / Double(r.decided) > 0.55, "Medium won \(r.wins)/\(r.decided)")
    }

    @Test func hardStaticLayerBeatsEasy() throws {
        // Full-strength Hard is too slow to play enough games in a debug build; its search
        // layer is covered by the release tournament. Here: the static hold-melds layer.
        var hard = HardPolicy()
        hard.simulatePlays = false
        let r = try matchup(hard, EasyPolicy(), games: 80)
        #expect(Double(r.wins) / Double(r.decided) > 0.55, "Hard (static) won \(r.wins)/\(r.decided)")
    }

    /// Prints one game's decision traces: `SCALA_TRACES=1 swift test --filter printTraces`
    @Test(.enabled(if: Environment.int("SCALA_TRACES") != nil))
    func printTraces() throws {
        let policies: [any TurnPolicy] = [HardPolicy(), MediumPolicy(), EasyPolicy()]
        _ = try playGame(policies, seed: 4, firstPlayer: 0) { seat, d in
            print("[\(policies[seat].name)] " + d.trace.joined(separator: "\n        "))
        }
    }

    /// Full strength ladder, release build recommended:
    /// `SCALA_TOURNAMENT=1 SCALA_GAMES=200 swift test -c release -Xswiftc -enable-testing --filter tournament`
    @Test(.enabled(if: Environment.tournament))
    func tournament() throws {
        let clock = ContinuousClock()
        let easy = EasyPolicy(), medium = MediumPolicy()
        var hard = HardPolicy()
        if let v = Environment.int("HARD_SAMPLES") { hard.samples = v }
        if let v = Environment.int("HARD_HORIZON") { hard.horizonRounds = v }
        if let v = Environment.int("HARD_DRAWSIM") { hard.simulateDraws = v != 0 }
        if let v = Environment.int("HARD_PLAYSIM") { hard.simulatePlays = v != 0 }
        if let v = Environment.int("HARD_PRIOR_PCT") { hard.priorWeight = Double(v) / 100 }
        if Environment.int("HARD_VS_EASY") != nil {
            print("TOURNAMENT Hard vs Easy: \(try matchup(hard, easy, games: Environment.games))")
            return
        }
        if Environment.int("MED_VS_EASY") != nil {
            print("TOURNAMENT Medium vs Easy: \(try matchup(medium, easy, games: Environment.games))")
            return
        }
        if Environment.int("HARD_VS_HOLD") != nil {
            var h = MediumPolicy()
            h.holdMelds = true
            print("TOURNAMENT Hard vs MediumHold: \(try matchup(hard, h, games: Environment.games))")
            return
        }
        if Environment.int("MED_HOLD") != nil {
            var h = MediumPolicy()
            h.holdMelds = true
            print("TOURNAMENT MediumHold vs Medium: \(try matchup(h, medium, games: Environment.games))")
            return
        }
        if Environment.int("AB") != nil {
            // A/B a Medium variant against stock Medium: DUP_PCT, PICK_PCT, PICK_CAP_PCT,
            // PICK_STAGE, PICK_HELD, HOLD, VS_EASY. Pass each as its own env word (zsh does not
            // split "$VARS").
            var a = MediumPolicy(), b = MediumPolicy()
            if let v = Environment.int("DUP_PCT") { a.duplicateCredit = Double(v) / 100 }
            if let v = Environment.int("PICK_PCT") { a.pickupDanger.perCard = Double(v) / 100 }
            if let v = Environment.int("PICK_CAP_PCT") { a.pickupDanger.cap = Double(v) / 100 }
            if Environment.int("PICK_STAGE") != nil { a.pickupDanger.byStage = true }
            if Environment.int("PICK_HELD") != nil { a.pickupDanger.heldOnly = true }
            if Environment.int("HOLD") != nil { a.holdMelds = true; b.holdMelds = true }
            if Environment.int("VS_EASY") != nil {
                print("TOURNAMENT variant vs Easy: \(try matchup(a, EasyPolicy(), games: Environment.games)); "
                    + "stock vs Easy: \(try matchup(b, EasyPolicy(), games: Environment.games))")
                return
            }
            print("TOURNAMENT variant vs Medium: \(try matchup(a, b, games: Environment.games))")
            return
        }
        if let w = Environment.int("QUAD_PCT") {
            var a = MediumPolicy(), b = MediumPolicy()
            a.quadBonus = Double(w) / 100
            b.quadBonus = 0
            a.quadBonusHouseRule = a.quadBonus
            a.holdMelds = Environment.int("QUAD_HOLD") != nil
            b.holdMelds = a.holdMelds
            print("TOURNAMENT Quad\(w)\(a.holdMelds ? "Hold" : "") vs no quad bonus: \(try matchup(a, b, games: Environment.games))")
            return
        }
        if Environment.int("MED_NODANGER") != nil {
            var nd = MediumPolicy()
            nd.dangerWeight = 0
            print("TOURNAMENT NoDanger vs Medium: \(try matchup(nd, medium, games: Environment.games))")
            print("TOURNAMENT Medium vs Medium: \(try matchup(medium, medium, games: Environment.games))")
            return
        }
        let games = Environment.games
        let only = Environment.int("ONLY_HVM") != nil
        let all: [(String, any TurnPolicy, any TurnPolicy)] = [("Medium vs Easy", medium, easy),
                                                               ("Hard vs Easy", hard, easy),
                                                               ("Hard vs Medium", hard, medium)]
        for (label, a, b) in only ? [all[2]] : all {
            var r: (wins: Int, decided: Int) = (0, 0)
            let t = clock.measure { r = (try? matchup(a, b, games: games)) ?? (0, 0) }
            print("TOURNAMENT \(label): \(r.wins)/\(r.decided) in \(t)")
        }
    }
}

enum Environment {
    static var tournament: Bool { getenv("SCALA_TOURNAMENT") != nil }
    static var games: Int { int("SCALA_GAMES") ?? 40 }
    /// Games are played under the house rule unless BASE_RULES is set.
    static var rules: RuleOptions { int("BASE_RULES") != nil ? .base : .house }
    static func int(_ name: String) -> Int? { getenv(name).flatMap { Int(String(cString: $0)) } }
}

#if canImport(Darwin)
import Darwin
#endif

@Suite struct HumanHeuristicTests {
    /// A spare copy with nothing new to offer rates worse than a loose single card…
    @Test func spareDuplicateIsWorseThanASingle() {
        var e = HandEvaluator.naive
        e.duplicateCredit = 0
        #expect(e.distance(Card.parse("7H 7H 8H KC"), opened: true)
                > e.distance(Card.parse("7H 8H KC 2S"), opened: true))
    }

    /// …but two copies that can go into separate melds (7♥ with 8♥, and with 7♠) are kept.
    @Test func duplicatesForSeparateMeldsKeepTheirValue() {
        var strict = HandEvaluator.naive, lenient = HandEvaluator.naive
        strict.duplicateCredit = 0
        lenient.duplicateCredit = 1
        let hand = Card.parse("7H 7H 8H 7S KC")
        #expect(strict.distance(hand, opened: true) == lenient.distance(hand, opened: true))
    }

    /// Medium throws the spare 7♥ rather than another card.
    @Test func mediumDiscardsTheSpareCopy() throws {
        let hand = Card.parse("7H 7H 8H QS QD QC 2C 3C 4C 9D 9S 9C KH JK")
        let used = Set(hand)
        let rest = Card.fullDeck.filter { !used.contains($0) }
        let g = GameState(players: [.init(hand: hand, hasOpened: true), .init(hand: Array(rest.prefix(13)), hasOpened: true)],
                          stock: Array(rest.dropFirst(14)), discardPile: [rest[13]], table: [],
                          current: 0, phase: .play)
        var rng = SeededRNG(seed: 1)
        var m = MediumPolicy()
        m.holdMelds = true
        let actions = m.play(g.view(for: 0), rng: &rng).actions
        #expect(actions.last == .discard(Card.parse("7H")[0]) || actions.last == .discard(Card.parse("7H 7H")[1]))
    }

    /// Discards related to the next player's held pickups get more dangerous as they near closing.
    @Test func pickupDangerGrowsLateInTheGame() {
        var d = PickupDanger()
        d.byStage = true
        let pickup = Card.parse("7H")
        let early = discardDanger(Card.parse("8H")[0], table: [],
                                  next: .init(seat: 1, handCount: 12, hasOpened: true), pickedUp: pickup, model: d)
        let late = discardDanger(Card.parse("8H")[0], table: [],
                                 next: .init(seat: 1, handCount: 3, hasOpened: true), pickedUp: pickup, model: d)
        let unrelated = discardDanger(Card.parse("2C")[0], table: [],
                                      next: .init(seat: 1, handCount: 3, hasOpened: true), pickedUp: pickup, model: d)
        #expect(early > 0 && late > early * 3)
        #expect(unrelated == 0)
    }
}

@Suite struct QuadBonusTests {
    /// Same cards bar one: keeping the fourth 7 (a spare for the closing discard) rates better
    /// than keeping a loose card.
    @Test func setOfFourRatesBetterThanTripleWithLooseCard() {
        var e = HandEvaluator.naive
        e.quadBonus = 0.3
        let quad = Card.parse("7S 7H 7D 7C 5S 6S")
        let triple = Card.parse("7S 7H 7D KC 5S 6S")
        #expect(e.distance(quad, opened: true) < e.distance(triple, opened: true))
    }
}

/// How often a Medium variant picks a different play than stock Medium, over self-play
/// positions. `SCALA_DIFF=1 swift test -c release -Xswiftc -enable-testing --filter decisionDiff`
@Test(.enabled(if: getenv("SCALA_DIFF") != nil))
func decisionDiff() throws {
    var dup = MediumPolicy(); dup.duplicateCredit = 1
    var pick = MediumPolicy(); pick.pickupDanger = PickupDanger()
    var quad = MediumPolicy(); quad.quadBonusHouseRule = quad.quadBonus
    let base = MediumPolicy()   // the variants above turn one behaviour back off
    var positions = 0, dupDiff = 0, pickDiff = 0, pickRelevant = 0, quadDiff = 0
    var rng = SeededRNG(seed: 3)
    for seed in 0..<200 {
        var g = GameState.deal(playerCount: 2, seed: UInt64(seed), rules: Environment.rules)
        while !g.isFinished {
            try g.apply(base.draw(g.view(for: g.current), rng: &rng).actions[0])
            if g.isFinished { break }
            let v = g.view(for: g.current)
            var r1 = rng, r2 = rng, r3 = rng, r4 = rng
            let a = base.play(v, rng: &r1).actions
            positions += 1
            if dup.play(v, rng: &r2).actions != a { dupDiff += 1 }
            if pick.play(v, rng: &r3).actions != a { pickDiff += 1 }
            if quad.play(v, rng: &r4).actions != a { quadDiff += 1 }
            if !(Knowledge(v).known[v.nextOpponent!.seat] ?? []).isEmpty { pickRelevant += 1 }
            for x in a { try g.apply(x) }
        }
    }
    print("DIFF positions \(positions): duplicates changed \(dupDiff), pickup changed \(pickDiff), "
        + "house-rule quad bonus changed \(quadDiff) "
        + "(next player holding a known pickup in \(pickRelevant))")
}
