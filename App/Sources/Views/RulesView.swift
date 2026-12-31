import SwiftUI
import ScalaEngine

/// The rules of the game as played in this app (base rules, plus the house rule when it's on).
/// The full write-up is GAME_RULES.md; keep the two in step.
struct RulesView: View {
    @AppStorage(Settings.noPlayableDiscardsKey) private var noPlayableDiscards = true
    @AppStorage(Settings.closeWithoutDiscardKey) private var closeWithoutDiscard = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                section("Goal", [
                    "Be the first to get rid of all your cards by laying them down in sets and runs. That's called closing, and it wins the game.",
                ])
                section("Cards", [
                    "Two decks of 52 plus 4 jokers: 108 cards.",
                    "Everyone gets 13 cards. The rest are the stock, face down; its top card is turned up to start the discard pile.",
                ])
                section("Sets and runs", [
                    "A set is 3 or 4 cards of the same rank in different suits: 7♠ 7♥ 7♦.",
                    "A run is 3 or more cards in a row in one suit: 5♥ 6♥ 7♥. An ace can be low (A 2 3) or high (Q K A), but a run can't wrap around (K A 2).",
                    "A joker can stand in for any card, at most two jokers per set or run. You say which card it stands for.",
                ])
                section("Your turn", [
                    "1. Draw the top card of the stock or of the discard pile.",
                    "2. If you like, lay down sets and runs, or add cards to any set or run on the table (yours or anyone's). You can swap a natural card for a joker on the table that stands for it, and take the joker.",
                    "3. Discard one card face up. That ends your turn (unless you've just closed).",
                ])
                section("Opening: 40 points", [
                    "The first time you lay down, your sets and runs must add up to at least 40 points, all in one turn.",
                    "Card values: 2–10 as numbered; J, Q and K are 10; an ace is 11 (or 1 at the low end of a run, A 2 3). A joker counts as the card it stands for.",
                    "Until you've opened you can't add cards to sets and runs on the table.",
                    "Before opening you may take the discard only if you open with it that same turn. If you take it and can't reach 40, use Undo to put it back.",
                ])
                section("Discarding", discardingRules)
                section("Closing", closingRules)
            }
            .navigationTitle("How to play")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("rules")
    }

    private var closingRules: [LocalizedStringKey] {
        [
            closeWithoutDiscard
                ? "You win when your hand is empty: lay down or add every card, or discard your last one. With the house rule (on in Settings) no final discard is needed: adding your last card to a set or run closes."
                : "You win by laying down everything but one card and discarding it. (The house rule in Settings lets you close by laying down or adding your last card, with no discard.)",
            "You may close on any turn, even your first.",
            "If the stock runs out, the discard pile is shuffled to make a new one.",
        ]
    }

    private var discardingRules: [LocalizedStringKey] {
        var rules: [LocalizedStringKey] = [
            "You can't discard the card you just took from the discard pile.",
            "Before opening, you can't discard a joker or a card that fits a set or run on the table.",
        ]
        if noPlayableDiscards {
            rules.append("House rule (on in Settings): even after opening, you can't discard a card that fits a set or run on the table — except your last card, whose discard wins the game. So you can't lay down in a way that leaves two or more cards that all fit the table.")
        } else {
            rules.append("Once you've opened, you may discard any card. (The house rule in Settings bans discarding a card that fits the table even after opening.)")
        }
        return rules
    }

    private func section(_ title: LocalizedStringKey, _ lines: [LocalizedStringKey]) -> some View {
        Section(title) {
            ForEach(lines.indices, id: \.self) { Text(lines[$0]).font(.callout) }
        }
    }
}
