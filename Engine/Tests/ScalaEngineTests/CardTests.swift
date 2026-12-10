import Testing
@testable import ScalaEngine

@Suite struct CardTests {
    @Test func deckComposition() {
        let deck = Card.fullDeck
        #expect(deck.count == 108)
        #expect(deck.filter(\.isJoker).count == 4)
        let faces = Dictionary(grouping: deck.compactMap(\.face), by: { $0 })
        #expect(faces.count == 52)
        #expect(faces.values.allSatisfy { $0.count == 2 })
    }

    @Test func parseAssignsDistinctCopies() {
        let cards = Card.parse("7S 7S JK JK AH")
        #expect(Set(cards).count == 5)
        #expect(cards[0].face == cards[1].face)
        #expect(cards[2].isJoker && cards[3].isJoker)
        #expect(cards[4].face == Face(.ace, .hearts))
    }

    @Test func handValues() {
        #expect(Card.parse("AS")[0].handValue == 11)
        #expect(Card.parse("KD")[0].handValue == 10)
        #expect(Card.parse("7C")[0].handValue == 7)
        #expect(Card.joker().handValue == 25)
    }

    @Test func seededRNGIsDeterministic() {
        var a = SeededRNG(seed: 42), b = SeededRNG(seed: 42)
        #expect(Card.fullDeck.shuffled(using: &a) == Card.fullDeck.shuffled(using: &b))
    }
}
