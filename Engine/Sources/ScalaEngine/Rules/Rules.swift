/// Base-rule constants (no optional variants).
public enum Rules {
    public static let handSize = 13
    public static let openingMinimum = 40
    public static let jokerHandValue = 25
    public static let minMeldSize = 3
    public static let maxSetSize = 4
    /// A 14-card sequence (whole suit + joker as the second Ace) is the longest possible.
    public static let maxRunSize = 14
    /// A meld may contain at most two jokers.
    public static let maxJokersPerMeld = 2
    /// A meld must contain at least one natural card (implied by the joker cap for 3+ cards,
    /// kept explicit so the invariant survives rule tweaks).
    public static let minNaturalsPerMeld = 1
}

/// Rule choices that vary from table to table, fixed for a deal.
public struct RuleOptions: Sendable, Hashable, Codable {
    /// House rule: no one may discard a card that plays on a table meld, even after opening
    /// (base rules ban it only before opening), closing discard included. A turn can't lay down
    /// cards so as to be left without a legal discard. When the bans leave no legal discard
    /// without any melding this turn, any card may be discarded.
    public var noPlayableDiscards: Bool

    public init(noPlayableDiscards: Bool = true) {
        self.noPlayableDiscards = noPlayableDiscards
    }

    /// The app's default: the house rule on.
    public static let house = RuleOptions()
    /// The base rules (GAME_RULES.md): playable discards banned only before opening.
    public static let base = RuleOptions(noPlayableDiscards: false)
}
