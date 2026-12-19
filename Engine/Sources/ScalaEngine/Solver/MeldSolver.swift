/// The best way to split a hand into melds plus leftover deadwood.
public struct MeldPartition: Sendable, Hashable, CustomStringConvertible {
    public let melds: [Meld]
    public let deadwood: [Card]

    /// Table points of the melds (what counts toward the 40-point opening).
    public var meldPoints: Int { melds.reduce(0) { $0 + $1.points } }
    /// Penalty value of the cards left over (Ace 11, Joker 25).
    public var deadwoodValue: Int { deadwood.reduce(0) { $0 + $1.handValue } }
    public var meldedCardCount: Int { melds.reduce(0) { $0 + $1.count } }

    public var description: String {
        let m = melds.map(\.description).joined(separator: " ")
        return "\(m) | deadwood: \(deadwood.sorted().map(\.description).joined(separator: " "))"
            + " (sets & runs \(meldPoints) pts, left over \(deadwoodValue))"
    }
}

/// Exact solver for partitioning a multiset of cards into non-overlapping melds.
///
/// Approach: enumerate every candidate meld *template* buildable from the hand (natural faces
/// used + number of jokers), then search with memoization over the remaining multiset. At each
/// node the lowest remaining natural face is either left as deadwood or covered by one of the
/// templates containing it, which visits every partition exactly once up to symmetry. Hands of
/// 13–14 cards solve in well under a millisecond, so higher-level AI can call this freely on
/// hypothetical hands.
public enum MeldSolver {
    public enum Objective: Sendable {
        /// Leave as little penalty value in hand as possible (Ace 11, Joker 25).
        case minimizeDeadwood
        /// Put as many table points down as possible (for the 40-point opening).
        case maximizeMeldPoints
        /// Meld as many cards as possible (fewest left to get rid of — what matters for closing
        /// first); ties broken by penalty value removed.
        case maximizeCardsMelded
    }

    public static func solve(_ cards: [Card], objective: Objective = .minimizeDeadwood) -> MeldPartition {
        var search = Search(cards: cards, objective: objective)
        let plan = search.best()
        return search.materialize(plan)
    }

    /// The best partition whose melds total at least `Rules.openingMinimum`, or nil if no
    /// opening is possible with these cards.
    public static func bestOpening(_ cards: [Card]) -> MeldPartition? {
        let p = solve(cards, objective: .maximizeMeldPoints)
        return p.meldPoints >= Rules.openingMinimum ? p : nil
    }

    /// The best opening (≥ `Rules.openingMinimum`) whose melds include `card`, or nil.
    /// Exact: every meld that could hold `card` is tried, with the best melds from the rest.
    public static func bestOpening(_ cards: [Card], including card: Card) -> MeldPartition? {
        guard cards.contains(card), bestOpening(cards) != nil else { return nil }
        let search = Search(cards: cards, objective: .maximizeMeldPoints)
        var best: MeldPartition?
        for t in search.templates.indices where search.templates[t].uses(card) {
            let first = search.materialize([t], prefer: card)
            let rest = solve(first.deadwood, objective: .maximizeMeldPoints)
            let p = MeldPartition(melds: first.melds + rest.melds, deadwood: rest.deadwood)
            if p.meldPoints >= Rules.openingMinimum, p.meldPoints > best?.meldPoints ?? 0 { best = p }
        }
        return best
    }
}

// MARK: - Search internals

/// A candidate meld described by the faces it consumes.
struct MeldTemplate {
    enum Shape {
        case set(Rank, jokerSuits: [Suit])
        /// `jokerPositions` are offsets within the run that a joker fills.
        case run(Suit, start: Int, length: Int, jokerPositions: [Int])
    }

    let shape: Shape
    let naturals: [Int]   // face indices, each at most once
    let jokers: Int
    let points: Int       // table points
    let handValue: Int    // penalty value removed from hand

    func uses(_ card: Card) -> Bool {
        card.face.map { naturals.contains($0.index) } ?? (jokers > 0)
    }

    func score(_ objective: MeldSolver.Objective) -> Int {
        switch objective {
        case .minimizeDeadwood: handValue
        case .maximizeMeldPoints: points
        case .maximizeCardsMelded: (naturals.count + jokers) * 1000 + handValue
        }
    }
}

/// Multiset of faces (counts 0...2) plus joker count, packed for hashing.
struct HandKey: Hashable {
    var lo: UInt64 = 0   // faces 0..<32, 2 bits each
    var hi: UInt64 = 0   // faces 32..<52, 2 bits each; jokers in bits 40..<43

    init(counts: [UInt8], jokers: Int) {
        for i in 0..<52 where counts[i] > 0 {
            if i < 32 { lo |= UInt64(counts[i]) << (2 * i) } else { hi |= UInt64(counts[i]) << (2 * (i - 32)) }
        }
        hi |= UInt64(jokers) << 40
    }
}

struct Search {
    let cards: [Card]
    let objective: MeldSolver.Objective
    var counts = [UInt8](repeating: 0, count: 52)
    var jokers = 0
    var templates: [MeldTemplate] = []
    var byFace: [[Int]] = Array(repeating: [], count: 52)
    var memo: [HandKey: (score: Int, choice: Int)] = [:]   // choice: template index or -1 = deadwood

    init(cards: [Card], objective: MeldSolver.Objective) {
        self.cards = cards
        self.objective = objective
        for c in cards {
            if let f = c.face { counts[f.index] += 1 } else { jokers += 1 }
        }
        templates = Search.enumerate(counts: counts, jokers: jokers)
        for (t, tpl) in templates.enumerated() {
            for f in tpl.naturals { byFace[f].append(t) }
        }
    }

    // MARK: Template enumeration

    static func enumerate(counts: [UInt8], jokers heldJokers: Int) -> [MeldTemplate] {
        var out: [MeldTemplate] = []
        let jokers = min(heldJokers, Rules.maxJokersPerMeld)   // usable in any one meld

        // Sets: choose a non-empty subset of present suits, fill to size 3 or 4 with jokers.
        for rank in Rank.allCases {
            let present = Suit.allCases.filter { counts[Face(rank, $0).index] > 0 }
            guard !present.isEmpty else { continue }
            for size in Rules.minMeldSize...Rules.maxSetSize {
                let lo = max(Rules.minNaturalsPerMeld, size - jokers), hi = min(size, present.count)
                guard lo <= hi else { continue }
                for k in lo...hi {
                    for suits in combinations(present, k) {
                        let missing = Suit.allCases.filter { !suits.contains($0) }
                        let jokerSuits = Array(missing.prefix(size - k))
                        out.append(MeldTemplate(
                            shape: .set(rank, jokerSuits: jokerSuits),
                            naturals: suits.map { Face(rank, $0).index },
                            jokers: size - k,
                            points: rank.handValue * size,
                            handValue: rank.handValue * k + Rules.jokerHandValue * (size - k)))
                    }
                }
            }
        }

        // Runs: every window [start, start+len) whose missing faces jokers can cover; also
        // variants that substitute a joker for a held natural (it may be needed elsewhere).
        for suit in Suit.allCases {
            for start in 1...12 {
                var present: [Int] = []   // offsets with a natural available
                var missing = 0
                for len in 1...(15 - start) {
                    let v = start + len - 1
                    let face = Face(suit: suit, sequenceValue: v)
                    // A natural Ace can't be used at both ends of the same run.
                    let aceTaken = v == 14 && start == 1 && present.contains(0)
                    if counts[face.index] > 0, !aceTaken { present.append(len - 1) } else { missing += 1 }
                    if missing > jokers { break }
                    guard len >= Rules.minMeldSize, present.count >= Rules.minNaturalsPerMeld else { continue }
                    let spare = jokers - missing
                    for drop in 0...min(spare, present.count - Rules.minNaturalsPerMeld) {
                        for dropped in combinations(present, drop) {
                            let naturals = present.filter { !dropped.contains($0) }
                            let jokerPositions = (0..<len).filter { !naturals.contains($0) }
                            let points = (start..<start + len).reduce(0) { $0 + Meld.sequencePoints($1) }
                            let handValue = naturals.reduce(0) {
                                $0 + Face(suit: suit, sequenceValue: start + $1).rank.handValue
                            } + Rules.jokerHandValue * jokerPositions.count
                            out.append(MeldTemplate(
                                shape: .run(suit, start: start, length: len, jokerPositions: jokerPositions),
                                naturals: naturals.map { Face(suit: suit, sequenceValue: start + $0).index },
                                jokers: jokerPositions.count,
                                points: points,
                                handValue: handValue))
                        }
                    }
                }
            }
        }
        return out
    }

    // MARK: Memoized search

    mutating func best() -> [Int] {
        _ = value()
        // Replay the memoized choices to recover the plan.
        var plan: [Int] = []
        while let first = counts.firstIndex(where: { $0 > 0 }) {
            let choice = memo[HandKey(counts: counts, jokers: jokers)]!.choice
            if choice < 0 {
                counts[first] -= 1
            } else {
                apply(choice, sign: -1)
                plan.append(choice)
            }
        }
        return plan
    }

    private mutating func value() -> Int {
        guard let first = counts.firstIndex(where: { $0 > 0 }) else { return 0 }
        let key = HandKey(counts: counts, jokers: jokers)
        if let hit = memo[key] { return hit.score }

        // Option 1: the lowest natural face stays in hand.
        counts[first] -= 1
        var bestScore = value()
        var bestChoice = -1
        counts[first] += 1

        // Option 2: cover it with a template.
        for t in byFace[first] where fits(t) {
            apply(t, sign: -1)
            let s = templates[t].score(objective) + value()
            apply(t, sign: 1)
            if s > bestScore {
                bestScore = s
                bestChoice = t
            }
        }
        memo[key] = (bestScore, bestChoice)
        return bestScore
    }

    private func fits(_ t: Int) -> Bool {
        let tpl = templates[t]
        return tpl.jokers <= jokers && tpl.naturals.allSatisfy { counts[$0] > 0 }
    }

    private mutating func apply(_ t: Int, sign: Int) {
        let tpl = templates[t]
        for f in tpl.naturals { counts[f] = UInt8(Int(counts[f]) + sign) }
        jokers += sign * tpl.jokers
    }

    // MARK: Back to physical cards

    /// `prefer` is used first among identical faces (or jokers), so it lands in the first meld
    /// that needs one.
    func materialize(_ plan: [Int], prefer: Card? = nil) -> MeldPartition {
        var pool: [Int: [Card]] = [:]
        var jokerPool: [Card] = []
        let ordered = cards.sorted().reversed().filter { $0 != prefer } + (prefer.map { [$0] } ?? [])
        for c in ordered {
            if let f = c.face { pool[f.index, default: []].append(c) } else { jokerPool.append(c) }
        }
        func take(_ f: Int) -> Card { pool[f]!.removeLast() }

        var melds: [Meld] = []
        for t in plan {
            let tpl = templates[t]
            switch tpl.shape {
            case .set(let rank, let jokerSuits):
                let cs = tpl.naturals.map(take) + (0..<tpl.jokers).map { _ in jokerPool.removeLast() }
                melds.append(Meld.set(rank: rank, cards: cs, jokerSuits: jokerSuits)!)
            case .run(let suit, let start, let length, let jokerPositions):
                let cs = (0..<length).map { off in
                    jokerPositions.contains(off)
                        ? jokerPool.removeLast()
                        : take(Face(suit: suit, sequenceValue: start + off).index)
                }
                melds.append(Meld.run(suit: suit, start: start, cards: cs)!)
            }
        }
        let deadwood = pool.values.flatMap { $0 } + jokerPool
        return MeldPartition(melds: melds, deadwood: deadwood.sorted())
    }
}
