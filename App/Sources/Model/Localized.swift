import Foundation
import ScalaEngine

/// Player-facing text built from engine values. The engine stays UI- and language-free (its
/// `description`s are English, for traces and tests); the app translates here, through the string
/// catalog (`Localizable.xcstrings`), in the iPhone's language.
enum Localized {
    /// "a set", "2 runs", "a set and 2 runs" (Italian: "un tris", "2 scale", "un tris e 2 scale").
    static func melds(_ melds: [Meld]) -> String {
        let sets = melds.filter(\.isSet).count
        let runs = melds.count - sets
        var parts: [String] = []
        if sets > 0 { parts.append(String(localized: "\(sets) sets")) }
        if runs > 0 { parts.append(String(localized: "\(runs) runs")) }
        return parts.formatted(.list(type: .and))
    }

    /// "Set" / "Run", for accessibility labels.
    static func noun(_ meld: Meld) -> String {
        meld.isSet ? String(localized: "Set") : String(localized: "Run")
    }

    /// "%lld cards" with the right plural.
    static func cards(_ n: Int) -> String { String(localized: "\(n) cards") }
}

extension Meld {
    var isSet: Bool { if case .set = kind { true } else { false } }
}

extension RuleViolation {
    /// The message shown to the player when a move is refused, as a sentence.
    var localizedMessage: String {
        switch self {
        case .gameOver: String(localized: "The game is over.")
        case .wrongPhase: String(localized: "Not allowed in this phase of the turn.")
        case .cardNotInHand(let c): String(localized: "\(c.description) is not in your hand.")
        case .duplicateCard(let c): String(localized: "\(c.description) is used twice.")
        case .discardPileEmpty: String(localized: "The discard pile is empty.")
        case .mustOpenWithDiscardCard(let c):
            String(localized: "You took \(c.description) from the discard pile, so you must open with it this turn.")
        case .mustOpenFirst: String(localized: "You must open before adding to sets and runs on the table.")
        case .openingTooLow(let p): String(localized: "Your opening is \(p) points; you need \(Rules.openingMinimum).")
        case .emptyMeld: String(localized: "No sets or runs given.")
        case .noSuchMeld: String(localized: "That set or run isn't on the table.")
        case .illegalExtension: String(localized: "That card can't be added there.")
        case .noJokerFor(let c): String(localized: "No joker in that set or run stands for \(c.description).")
        case .mustKeepCardToDiscard: String(localized: "You must keep a card to discard.")
        case .cannotDiscardJokerBeforeOpening: String(localized: "You can't discard a joker before opening.")
        case .cannotDiscardPlayableBeforeOpening(let c):
            String(localized: "You can't discard \(c.description): it fits on the table and you haven't opened.")
        case .cannotDiscardPlayable(let c): String(localized: "You can't discard \(c.description): it fits on the table.")
        case .mustKeepDiscardableCard:
            String(localized: "Keep a card you can discard: every card left would fit on the table.")
        case .cannotDiscardCardTakenFromDiscard:
            String(localized: "You can't discard the card you just took from the discard pile.")
        }
    }
}
