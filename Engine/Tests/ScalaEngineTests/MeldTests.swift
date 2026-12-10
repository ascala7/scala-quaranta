import Testing
@testable import ScalaEngine

@Suite struct MeldTests {
    func melds(_ s: String) -> [Meld] { Meld.interpretations(of: Card.parse(s)) }

    @Test func validSets() {
        #expect(melds("3D 3H 3S").count == 1)
        #expect(melds("KC KD KH KS").first?.points == 40)
        #expect(melds("AC AD AH").first?.points == 33)
    }

    @Test func invalidSets() {
        #expect(melds("9H 9C 9C").isEmpty)          // duplicate suit
        #expect(melds("9H 9C").isEmpty)             // too short
        #expect(melds("9H 9C 9D 9S 9H").isEmpty)    // five cards
    }

    @Test func setWithJokerOffersEachMissingSuit() {
        let ms = melds("10H 10S JK")
        #expect(ms.count == 2)
        #expect(Set(ms.map { $0.represents[2].suit }) == [.clubs, .diamonds])
        #expect(ms.allSatisfy { $0.points == 30 })
    }

    @Test func runs() {
        #expect(melds("5S 6S 7S 8S").first?.points == 26)
        #expect(melds("AH 2H 3H").first?.points == 6)       // low Ace = 1
        #expect(melds("QH KH AH").first?.points == 31)      // high Ace = 11
        #expect(melds("KH AH 2H").isEmpty)                   // no wrap
        #expect(melds("5S 6S 8S").isEmpty)
        #expect(melds("5S 6H 7S").isEmpty)
    }

    @Test func runJokerPositionsFromRulesExample() {
        // "Joker-♣9-♣8, ♦5-♥5-♠5" opens at 42 when the joker is the ♣10.
        let ms = melds("JK 9C 8C")
        let points = Set(ms.map(\.points))
        #expect(points == [24, 27])   // 7-8-9 or 8-9-10
        let set = melds("5D 5H 5S")[0]
        #expect(ms.map(\.points).max()! + set.points == 42)
    }

    @Test func fullSuitPlusJokerIsLegal() {
        let ms = melds("AS 2S 3S 4S 5S 6S 7S 8S 9S 10S JS QS KS JK")
        #expect(ms.contains { $0.count == 14 })
        #expect(melds("AS 2S 3S 4S 5S 6S 7S 8S 9S 10S JS QS KS AS").isEmpty) // two natural Aces
    }

    @Test func atMostTwoJokersPerMeld() {
        #expect(!melds("7S JK JK").isEmpty)
        #expect(!melds("7S 8S JK JK").isEmpty)
        #expect(melds("7S JK JK JK").isEmpty)
        #expect(melds("JK JK JK").isEmpty)
        let set = melds("8C JK JK")[0]
        #expect(!set.accepts(.joker(2)))
        #expect(set.accepts(Card.parse("8D")[0]) || set.accepts(Card.parse("8S")[0]))
        let run = Meld.run(suit: .spades, start: 5, cards: [.joker()] + Card.parse("6S") + [.joker(1)])!
        #expect(run.additions(of: .joker(2)).isEmpty)
    }

    @Test func extendingRuns() {
        let run = melds("5S 6S 7S")[0]
        #expect(run.accepts(Card.parse("4S")[0]))
        #expect(run.accepts(Card.parse("8S")[0]))
        #expect(!run.accepts(Card.parse("9S")[0]))
        #expect(!run.accepts(Card.parse("6S")[0]))
        #expect(run.additions(of: .joker()).count == 2)
    }

    @Test func extendingSets() {
        let set = melds("8C 8D 8H")[0]
        #expect(set.accepts(Card.parse("8S")[0]))
        #expect(!set.accepts(Card.parse("8C")[0]))
        let four = set.additions(of: Card.parse("8S")[0])[0]
        #expect(!four.accepts(.joker()))
    }

    @Test func rulesExampleJokerExtension() {
        // Joker-♠7-♠8: joker is the ♠6, so ♠5 and ♠9 extend it but ♠6 and ♠10 do not.
        let m = Meld.run(suit: .spades, start: 6, cards: [.joker()] + Card.parse("7S 8S"))!
        let c = Card.parse("5S 9S 6S 10S")
        #expect(m.accepts(c[0]) && m.accepts(c[1]))
        #expect(!m.accepts(c[2]) && !m.accepts(c[3]))
    }

    @Test func jokerSwap() {
        let m = Meld.run(suit: .spades, start: 6, cards: [.joker()] + Card.parse("7S 8S"))!
        let (swapped, joker) = m.replacingJoker(with: Card.parse("6S")[0])!
        #expect(joker.isJoker)
        #expect(swapped.jokerCount == 0)
        #expect(m.replacingJoker(with: Card.parse("9S")[0]) == nil)
    }
}
