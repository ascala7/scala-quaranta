/// A validated set or sequence. Instances can only be created through the validating
/// factories, so any `Meld` value is legal under base rules.
public struct Meld: Hashable, Sendable, Codable, CustomStringConvertible {
    public enum Kind: Hashable, Sendable, Codable {
        /// Three or four cards of `rank` in distinct suits.
        case set(Rank)
        /// Consecutive cards of `suit`; `start` is the sequence value (1...14) of the first card,
        /// where 1 is a low Ace and 14 a high Ace.
        case run(Suit, start: Int)
    }

    public enum End: Sendable, Hashable { case low, high }

    public private(set) var kind: Kind
    /// For a run, ordered low → high.
    public private(set) var cards: [Card]
    /// The face each card stands for (parallel to `cards`); jokers resolve to a specific face.
    public private(set) var represents: [Face]

    private init(kind: Kind, cards: [Card], represents: [Face]) {
        self.kind = kind
        self.cards = cards
        self.represents = represents
    }

    public var count: Int { cards.count }
    public var jokerCount: Int { cards.filter(\.isJoker).count }

    /// Points this meld is worth on the table (jokers take the value of the represented card;
    /// an Ace is 1 in a low sequence, 11 otherwise). Used for the 40-point opening.
    public var points: Int {
        switch kind {
        case .set(let rank):
            return rank.handValue * cards.count
        case .run(_, let start):
            return (start..<start + cards.count).reduce(0) { $0 + Meld.sequencePoints($1) }
        }
    }

    static func sequencePoints(_ v: Int) -> Int {
        switch v {
        case 1: 1
        case 14: 11
        case 11...13: 10
        default: v
        }
    }

    public var description: String {
        let body = zip(cards, represents).map { card, face in
            card.isJoker ? "🃏(\(face))" : card.description
        }.joined(separator: " ")
        return "[\(body)]"
    }

    // MARK: - Validating factories

    /// A set of `rank`. `jokerSuits` declares, in order, the suit each joker in `cards` stands for.
    public static func set(rank: Rank, cards: [Card], jokerSuits: [Suit]) -> Meld? {
        guard (Rules.minMeldSize...Rules.maxSetSize).contains(cards.count) else { return nil }
        let jokers = cards.filter(\.isJoker).count
        guard jokers == jokerSuits.count, jokers <= Rules.maxJokersPerMeld,
              cards.count - jokers >= Rules.minNaturalsPerMeld else { return nil }
        var js = jokerSuits.makeIterator()
        var represents: [Face] = []
        for card in cards {
            if let face = card.face {
                guard face.rank == rank else { return nil }
                represents.append(face)
            } else {
                represents.append(Face(rank, js.next()!))
            }
        }
        guard Set(represents.map(\.suit)).count == represents.count else { return nil }
        return Meld(kind: .set(rank), cards: cards, represents: represents)
    }

    /// A sequence of `suit` starting at sequence value `start`; `cards` in order, jokers stand
    /// for whatever position they occupy.
    public static func run(suit: Suit, start: Int, cards: [Card]) -> Meld? {
        let end = start + cards.count - 1
        guard (Rules.minMeldSize...Rules.maxRunSize).contains(cards.count),
              start >= 1, end <= 14 else { return nil }
        var represents: [Face] = []
        var naturals = 0
        for (i, card) in cards.enumerated() {
            let face = Face(suit: suit, sequenceValue: start + i)
            if let f = card.face {
                guard f == face else { return nil }
                naturals += 1
            }
            represents.append(face)
        }
        guard naturals >= Rules.minNaturalsPerMeld,
              cards.count - naturals <= Rules.maxJokersPerMeld else { return nil }
        // A sequence may not use two natural Aces of its suit (low and high).
        if start == 1, end == 14, !cards.first!.isJoker, !cards.last!.isJoker { return nil }
        return Meld(kind: .run(suit, start: start), cards: cards, represents: represents)
    }

    /// Every legal meld that uses exactly these cards (in any order), covering the possible
    /// joker assignments. Useful for turning a human's card selection into a meld.
    public static func interpretations(of cards: [Card]) -> [Meld] {
        let naturals = cards.filter { !$0.isJoker }
        let jokers = cards.filter(\.isJoker)
        guard let first = naturals.first?.face else { return [] }
        var results: [Meld] = []

        // Sets
        if naturals.allSatisfy({ $0.face!.rank == first.rank }), cards.count <= Rules.maxSetSize {
            let missing = Suit.allCases.filter { s in !naturals.contains { $0.face!.suit == s } }
            for suits in combinations(missing, jokers.count) {
                if let m = set(rank: first.rank, cards: naturals.sorted() + jokers, jokerSuits: suits) {
                    results.append(m)
                }
            }
        }

        // Runs
        if naturals.allSatisfy({ $0.face!.suit == first.suit }) {
            let n = cards.count
            if n >= Rules.minMeldSize, n <= Rules.maxRunSize {
                for start in 1...(15 - n) {
                    var pool = naturals
                    var jokerPool = jokers
                    var ordered: [Card] = []
                    for v in start..<start + n {
                        let face = Face(suit: first.suit, sequenceValue: v)
                        if let i = pool.firstIndex(where: { $0.face == face }) {
                            ordered.append(pool.remove(at: i))
                        } else if let j = jokerPool.popLast() {
                            ordered.append(j)
                        } else {
                            break
                        }
                    }
                    if pool.isEmpty, ordered.count == n,
                       let m = run(suit: first.suit, start: start, cards: ordered) {
                        results.append(m)
                    }
                }
            }
        }
        return results
    }

    // MARK: - Extending melds on the table

    /// Every meld resulting from legally adding `card` to this meld.
    public func additions(of card: Card) -> [Meld] {
        switch kind {
        case .set(let rank):
            guard cards.count < Rules.maxSetSize else { return [] }
            let used = Set(represents.map(\.suit))
            if let face = card.face {
                guard face.rank == rank, !used.contains(face.suit) else { return [] }
                return [Meld(kind: kind, cards: cards + [card], represents: represents + [face])]
            }
            guard jokerCount < Rules.maxJokersPerMeld else { return [] }
            return Suit.allCases.filter { !used.contains($0) }.map {
                Meld(kind: kind, cards: cards + [card], represents: represents + [Face(rank, $0)])
            }
        case .run:
            return [End.low, .high].compactMap { adding(card, at: $0) }
        }
    }

    /// Adds `card` to one end of a run (returns nil for sets or illegal additions).
    public func adding(_ card: Card, at end: End) -> Meld? {
        guard case .run(let suit, let start) = kind else { return nil }
        switch end {
        case .low: return Meld.run(suit: suit, start: start - 1, cards: [card] + cards)
        case .high: return Meld.run(suit: suit, start: start, cards: cards + [card])
        }
    }

    /// Whether `card` could be added to this meld in some way.
    public func accepts(_ card: Card) -> Bool { !additions(of: card).isEmpty }

    /// Replaces a joker standing for `card`'s face with `card`, returning the new meld and
    /// the freed joker. Nil if no joker here represents that face.
    public func replacingJoker(with card: Card) -> (meld: Meld, joker: Card)? {
        guard let face = card.face,
              let i = cards.indices.first(where: { cards[$0].isJoker && represents[$0] == face })
        else { return nil }
        var m = self
        let joker = m.cards[i]
        m.cards[i] = card
        return (m, joker)
    }
}

/// All k-element combinations of `items`, preserving order.
func combinations<T>(_ items: [T], _ k: Int) -> [[T]] {
    if k == 0 { return [[]] }
    guard items.count >= k else { return [] }
    var out: [[T]] = []
    for i in 0...(items.count - k) {
        for rest in combinations(Array(items[(i + 1)...]), k - 1) {
            out.append([items[i]] + rest)
        }
    }
    return out
}

// MARK: - Wording shown to players ("set" and "run"; "meld" is code-only)

extension Meld {
    /// "set" or "run".
    public var noun: String {
        if case .set = kind { "set" } else { "run" }
    }

    /// "a set", "2 runs", "a set and 2 runs".
    public static func phrase(_ melds: [Meld]) -> String {
        let sets = melds.filter { if case .set = $0.kind { true } else { false } }.count
        let runs = melds.count - sets
        func count(_ n: Int, _ noun: String) -> String? {
            n == 0 ? nil : n == 1 ? "a \(noun)" : "\(n) \(noun)s"
        }
        return [count(sets, "set"), count(runs, "run")].compactMap { $0 }.joined(separator: " and ")
    }
}
