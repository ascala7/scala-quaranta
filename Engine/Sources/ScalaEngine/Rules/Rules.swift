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
