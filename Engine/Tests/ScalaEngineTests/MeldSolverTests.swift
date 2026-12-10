import Testing
@testable import ScalaEngine

@Suite struct MeldSolverTests {
    @Test func emptyAndJunkHands() {
        #expect(MeldSolver.solve([]).melds.isEmpty)
        let junk = MeldSolver.solve(Card.parse("2C 5D 9H KS"))
        #expect(junk.melds.isEmpty)
        #expect(junk.deadwoodValue == 26)
    }

    @Test func prefersSetPlusRunOverOverlap() {
        // ♣9-♦9-♥9 and ♥9-♥8-♥7 can't share the ♥9; with two ♥9s both melds go down.
        let p = MeldSolver.solve(Card.parse("9C 9D 9H 9H 8H 7H"))
        #expect(p.deadwood.isEmpty)
        #expect(p.melds.count == 2)
    }

    @Test func overlapForcesAChoice() {
        // Only one ♥9: set 9♣9♦9♥ leaves 7♥8♥ (15); run 7-8-9♥ leaves 9♣9♦ (18).
        let p = MeldSolver.solve(Card.parse("9C 9D 9H 8H 7H"))
        #expect(p.deadwoodValue == 15)
    }

    @Test func openingFromRulesExample() {
        let opening = MeldSolver.bestOpening(Card.parse("JK 9C 8C 5D 5H 5S 2H"))
        #expect(opening?.meldPoints == 42)
        #expect(MeldSolver.bestOpening(Card.parse("2C 3C 4C 2D 2H 2S")) == nil)
    }

    @Test func objectivesDiffer() {
        // A♥2♥3♥ scores only 6 table points but removes 16 hand value.
        let cards = Card.parse("AH 2H 3H")
        #expect(MeldSolver.solve(cards, objective: .maximizeMeldPoints).meldPoints == 6)
        #expect(MeldSolver.solve(cards).deadwood.isEmpty)
    }

    @Test func partitionsAreLegalAndConserveCards() {
        var rng = SeededRNG(seed: 7)
        for _ in 0..<300 {
            let hand = Array(Card.fullDeck.shuffled(using: &rng).prefix(14))
            let p = MeldSolver.solve(hand)
            let used = p.melds.flatMap(\.cards) + p.deadwood
            #expect(used.sorted() == hand.sorted())
            for m in p.melds {
                #expect(!Meld.interpretations(of: m.cards).isEmpty)
            }
        }
    }

    @Test func matchesBruteForceOnDenseHands() {
        // Draw from a narrow pool (2 suits, 6 ranks, jokers) so hands are meld-rich.
        let pool = Card.fullDeck.filter { c in
            guard let f = c.face else { return true }
            return [.hearts, .spades].contains(f.suit) && (4...9).contains(f.rank.rawValue)
        }
        var rng = SeededRNG(seed: 2026)
        for _ in 0..<150 {
            let hand = Array(pool.shuffled(using: &rng).prefix(11))
            for objective in [MeldSolver.Objective.minimizeDeadwood, .maximizeMeldPoints] {
                let p = MeldSolver.solve(hand, objective: objective)
                let got = objective == .minimizeDeadwood
                    ? hand.reduce(0) { $0 + $1.handValue } - p.deadwoodValue
                    : p.meldPoints
                #expect(got == BruteForce.best(hand, objective: objective), "\(hand)")
            }
        }
    }

    @Test func cardCountObjective() {
        // One joker, two uses: fill 2-3-🃏-5♠ (4 cards melded, leaves K♣K♦ = 20) or make
        // K♣K♦🃏 (3 cards, leaves 2-3-5♠ = 10). Least deadwood takes the kings; most cards the run.
        let cards = Card.parse("2S 3S 5S KC KD JK")
        #expect(MeldSolver.solve(cards).meldedCardCount == 3)
        #expect(MeldSolver.solve(cards, objective: .maximizeCardsMelded).meldedCardCount == 4)
    }

    @Test func jokerCapRespected() {
        // Four jokers + one card: at most two jokers per meld, so 7♠ + 2 jokers, rest deadwood.
        let p = MeldSolver.solve(Card.parse("7S JK JK JK JK"))
        #expect(p.melds.allSatisfy { $0.jokerCount <= 2 })
        #expect(p.deadwood.filter(\.isJoker).count == 2)
    }

    @Test func fastEnoughForRollouts() {
        var rng = SeededRNG(seed: 99)
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<500 {
                _ = MeldSolver.solve(Array(Card.fullDeck.shuffled(using: &rng).prefix(14)))
            }
        }
        #expect(elapsed < .seconds(5), "500 solves took \(elapsed)")
    }
}

/// Reference solver: every subset of physical cards that forms a meld, combined by exact DP
/// over bitmasks. Exponential, only for small hands.
enum BruteForce {
    static func best(_ hand: [Card], objective: MeldSolver.Objective) -> Int {
        let n = hand.count
        var meldValue = [Int](repeating: -1, count: 1 << n)
        for mask in 1..<(1 << n) where mask.nonzeroBitCount >= 3 {
            let cards = (0..<n).filter { mask & (1 << $0) != 0 }.map { hand[$0] }
            let scores = Meld.interpretations(of: cards).map {
                objective == .maximizeMeldPoints ? $0.points : $0.cards.reduce(0) { $0 + $1.handValue }
            }
            if let s = scores.max() { meldValue[mask] = s }
        }
        var memo = [Int: Int]()
        func f(_ mask: Int) -> Int {
            if mask == 0 { return 0 }
            if let v = memo[mask] { return v }
            let low = mask & -mask
            var best = f(mask ^ low)
            var sub = mask
            while sub > 0 {
                if sub & low != 0, meldValue[sub] >= 0 { best = max(best, meldValue[sub] + f(mask ^ sub)) }
                sub = (sub - 1) & mask
            }
            memo[mask] = best
            return best
        }
        return f((1 << n) - 1)
    }
}
