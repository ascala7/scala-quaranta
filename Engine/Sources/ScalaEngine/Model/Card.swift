public enum Suit: Int, CaseIterable, Sendable, Hashable, Codable, Comparable {
    case clubs, diamonds, hearts, spades

    public static func < (a: Suit, b: Suit) -> Bool { a.rawValue < b.rawValue }

    public var symbol: String {
        switch self {
        case .clubs: "♣"
        case .diamonds: "♦"
        case .hearts: "♥"
        case .spades: "♠"
        }
    }

    /// Single-letter code used by `Card.parse` (C, D, H, S).
    public var letter: Character {
        switch self {
        case .clubs: "C"
        case .diamonds: "D"
        case .hearts: "H"
        case .spades: "S"
        }
    }
}

public enum Rank: Int, CaseIterable, Sendable, Hashable, Codable, Comparable {
    case ace = 1, two, three, four, five, six, seven, eight, nine, ten, jack, queen, king

    public static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }

    /// Value of this rank when left in hand, or in a set / high sequence.
    public var handValue: Int {
        switch self {
        case .ace: 11
        case .jack, .queen, .king: 10
        default: rawValue
        }
    }

    public var symbol: String {
        switch self {
        case .ace: "A"
        case .jack: "J"
        case .queen: "Q"
        case .king: "K"
        default: String(rawValue)
        }
    }
}

/// A card's face (rank + suit), independent of which physical copy it is.
public struct Face: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let rank: Rank
    public let suit: Suit

    public init(_ rank: Rank, _ suit: Suit) {
        self.rank = rank
        self.suit = suit
    }

    /// Dense index 0..<52, suit-major.
    public var index: Int { suit.rawValue * 13 + rank.rawValue - 1 }

    public init(index: Int) {
        precondition((0..<52).contains(index))
        self.init(Rank(rawValue: index % 13 + 1)!, Suit(rawValue: index / 13)!)
    }

    /// Face at a sequence position. Positions run 1...14 where 1 is a low Ace and 14 a high Ace.
    public init(suit: Suit, sequenceValue v: Int) {
        precondition((1...14).contains(v))
        self.init(Rank(rawValue: v == 14 ? 1 : v)!, suit)
    }

    public static func < (a: Face, b: Face) -> Bool { a.index < b.index }

    public var description: String { rank.symbol + suit.symbol }
}

/// A physical card. The double deck has 108 cards with stable ids:
/// 0..<52 first deck, 52..<104 second deck, 104..<108 jokers.
public struct Card: Hashable, Sendable, Codable, Comparable, Identifiable, CustomStringConvertible {
    public static let deckSize = 108
    public static let jokerCount = 4

    public let id: Int

    public init(id: Int) {
        precondition((0..<Card.deckSize).contains(id))
        self.id = id
    }

    public init(_ face: Face, copy: Int = 0) {
        precondition(copy == 0 || copy == 1)
        self.init(id: face.index + 52 * copy)
    }

    public static func joker(_ n: Int = 0) -> Card {
        precondition((0..<jokerCount).contains(n))
        return Card(id: 104 + n)
    }

    public var isJoker: Bool { id >= 104 }

    /// The face, or nil for a joker.
    public var face: Face? { isJoker ? nil : Face(index: id % 52) }

    /// Penalty value when left in hand: face value, Ace 11, Joker 25.
    public var handValue: Int { face?.rank.handValue ?? Rules.jokerHandValue }

    public static func < (a: Card, b: Card) -> Bool {
        // Sort by face first so duplicates sit together; jokers last.
        let ka = a.face?.index ?? 52, kb = b.face?.index ?? 52
        return ka != kb ? ka < kb : a.id < b.id
    }

    public var description: String { face?.description ?? "🃏" }
}

extension Card {
    /// All 108 cards in id order.
    public static var fullDeck: [Card] { (0..<deckSize).map(Card.init(id:)) }

    /// Parses whitespace-separated card codes like `"7S 10H AD JK"` (JK = joker).
    /// Repeated faces get successive physical copies, so `"7S 7S"` yields both 7♠s.
    /// Intended for tests, fixtures and debug tooling.
    public static func parse(_ text: String) -> [Card] {
        var used: [Face: Int] = [:]
        var jokers = 0
        return text.split(whereSeparator: \.isWhitespace).map { token in
            let t = token.uppercased()
            if t == "JK" || t == "*" {
                defer { jokers += 1 }
                return .joker(jokers)
            }
            guard let suitChar = t.last,
                  let suit = Suit.allCases.first(where: { $0.letter == suitChar }) else {
                preconditionFailure("bad card code \(token)")
            }
            let r = String(t.dropLast())
            let rank: Rank? = switch r {
            case "A": .ace
            case "J": .jack
            case "Q": .queen
            case "K": .king
            default: Int(r).flatMap(Rank.init(rawValue:))
            }
            guard let rank else { preconditionFailure("bad card code \(token)") }
            let face = Face(rank, suit)
            let copy = used[face, default: 0]
            used[face] = copy + 1
            return Card(face, copy: copy)
        }
    }
}
