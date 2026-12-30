import Foundation
import Observation
import SwiftUI
import ScalaEngine

struct AILogEntry: Identifiable, Hashable {
    let id = UUID()
    let seat: Int
    let player: String
    let lines: [String]
}

enum HandSort: String, CaseIterable, Codable {
    case suit, rank

    mutating func toggle() { self = self == .suit ? .rank : .suit }

    func sorted(_ cards: [Card]) -> [Card] {
        switch self {
        case .suit:
            return cards.sorted()
        case .rank:
            return cards.sorted { a, b in
                let ka = a.face.map { ($0.rank.rawValue, $0.suit.rawValue) } ?? (99, 0)
                let kb = b.face.map { ($0.rank.rawValue, $0.suit.rawValue) } ?? (99, 0)
                return ka != kb ? ka < kb : a.id < b.id
            }
        }
    }
}

/// Something a computer did that's easy to miss, shown in a banner for a few seconds.
struct Announcement: Identifiable, Equatable {
    let id = UUID()
    let seat: Int
    let text: String
    var card: Card?
}

/// A joker (or ace) can be placed more than one way: the player picks which.
struct MeldChoice: Identifiable {
    enum Purpose { case stage, extend(meldIndex: Int, card: Card) }

    let id = UUID()
    let title: String
    let purpose: Purpose
    let options: [Meld]

    static func label(_ meld: Meld) -> String {
        zip(meld.cards, meld.represents).map { card, face in
            card.isJoker ? "🃏=\(face)" : card.description
        }.joined(separator: " ") + "  ·  " + String(localized: "\(meld.points) pts")
    }
}

/// Bridges the pure engine to SwiftUI: owns the `GameState`, the human's in-progress choices
/// (selection, melds staged but not yet laid down), and the AI turn loop.
@Observable @MainActor
final class GameViewModel {
    let config: GameConfig
    let human = 0
    private(set) var state: GameState
    private let policies: [Int: any TurnPolicy]

    var selected: Set<Card> = []
    /// Melds the human has assembled this turn but not yet laid down (they open together).
    private(set) var staged: [Meld] = []
    /// The last sort applied (the sort button alternates).
    private(set) var handSort: HandSort = .rank
    /// The human's own arrangement of their hand (drag to reorder). Cards not in it yet —
    /// fresh draws, a joker won by a swap — show at the right end.
    private(set) var handOrder: [Card] = []
    /// Set when the human must choose how a joker (or ace) is placed.
    var pendingChoice: MeldChoice?
    /// Show the inline ticker with the latest AI decision trace.
    var showReasoning: Bool
    /// Full reasoning log sheet.
    var showReasoningLog = false
    private(set) var message: String?
    private(set) var aiLog: [AILogEntry] = []
    private(set) var thinkingSeat: Int?
    /// One line per computer turn since the player last discarded, shown under the table
    /// (if turn summaries are on), e.g. "Matteo drew, laid down a run and discarded the K♥".
    private(set) var turnSummaries: [TurnSummary] = []

    /// Clears the summary box until the next computer turn (the setting stays on).
    func dismissTurnSummaries() { turnSummaries = [] }
    /// Banner for notable computer moves (taking the discard).
    private(set) var announcement: Announcement?
    /// Computer players' names, by seat.
    let names: [Int: String]

    enum ResultsPanel { case pending, shown, hidden }
    /// Once the deal is over: the results panel appears after a moment (so the final play is
    /// seen), and the player can hide it to study the table.
    var resultsPanel: ResultsPanel = .pending

    private var undoStack: [GameState] = []
    private var rng: SeededRNG
    private var aiTask: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?
    private var announcementTask: Task<Void, Never>?

    static let italianNames = ["Giulia", "Marco", "Chiara", "Luca", "Sofia", "Matteo", "Elena", "Paolo",
                               "Giorgia", "Davide", "Bianca", "Enzo", "Rosa", "Franco", "Lucia", "Pietro",
                               "Vittoria", "Salvo", "Carla", "Nino", "Teresa", "Gianni", "Alessia", "Rocco"]

    /// The computers' names for a deal (seeded, so a resumed game keeps them).
    static func computerNames(for config: GameConfig) -> [Int: String] {
        var nameRNG = SeededRNG(seed: config.seed ^ 0xA0C1)
        let picked = italianNames.shuffled(using: &nameRNG)
        return Dictionary(uniqueKeysWithValues: (1..<config.playerCount).map { ($0, picked[$0 - 1]) })
    }

    init(config: GameConfig) {
        self.config = config
        showReasoning = config.showReasoning
        state = GameState.deal(playerCount: config.playerCount, seed: config.seed,
                               firstPlayer: Int(config.seed % UInt64(config.playerCount)),
                               rules: Settings.rules)
        rng = SeededRNG(seed: config.seed ^ 0x5CA1A)
        names = Self.computerNames(for: config)
        var p: [Int: any TurnPolicy] = [:]
        for seat in 1..<config.playerCount { p[seat] = config.difficulty.makePolicy() }
        policies = p
        prefill(turns: config.prefillTurns)
        // The dealt hand starts sorted by rank, then suit (the default sort).
        handOrder = handSort.sorted(state.players[human].hand)
        save()
    }

    /// Picks a saved game back up exactly where it was left.
    convenience init(saved: SavedGame) {
        var config = saved.config
        config.prefillTurns = 0
        self.init(config: config)
        state = saved.state
        rng = saved.aiRNG
        handSort = saved.handSort
        handOrder = saved.handOrder
        // 1.0 didn't save Undo: someone who took the discard before opening and then left the app
        // came back unable to open or undo. Give them back the step that returns the card.
        undoStack = saved.undoStack
            ?? (state.current == human && state.mustOpenWith != nil ? state.returningDiscard().map { [$0] } : nil)
            ?? []
        save()   // the designated init saved a fresh deal; put the real game back
    }

    // MARK: - Saving and stats

    private var statsRecorded = false

    /// Writes the game to disk (the app may be closed at any moment).
    func save() {
        guard config.persist, !state.isFinished else { return }
        GameStore.save(SavedGame(config: config, state: state, aiRNG: rng, handOrder: handOrder,
                                 handSort: handSort, savedAt: .now, undoStack: undoStack))
    }

    /// Records the finished game in the stats and drops the save. Runs once per game.
    private func finishIfOver() {
        guard state.isFinished, !statsRecorded else { return }
        statsRecorded = true
        guard config.persist else { return }
        StatsStore.record(state, seat: human, difficulty: config.difficulty)
        GameStore.clear()
    }

    /// Leaving an unfinished game for a new one: it counts as played and lost.
    func abandon() {
        stop()
        guard !state.isFinished, !statsRecorded else { return }
        statsRecorded = true
        guard config.persist else { return }
        StatsStore.record(state, seat: human, difficulty: config.difficulty)
        GameStore.clear()
    }

    // MARK: - Derived state

    var isHumanTurn: Bool { state.current == human && !state.isFinished }
    var me: GameState.Player { state.players[human] }
    var stagedCards: Set<Card> { Set(staged.flatMap(\.cards)) }
    var stagedPoints: Int { staged.reduce(0) { $0 + $1.points } }

    /// The human's hand as displayed: their arrangement, minus staged cards, new cards last.
    var hand: [Card] {
        let staged = stagedCards
        let inHand = Set(me.hand)
        let arranged = Set(handOrder)
        return handOrder.filter { inHand.contains($0) && !staged.contains($0) }
            + me.hand.filter { !arranged.contains($0) && !staged.contains($0) }
    }

    /// Sorts the hand, alternating suit / rank on each call.
    func sortHand() {
        handSort.toggle()
        handOrder = handSort.sorted(me.hand)
    }

    /// Moves `card` to position `index` of the displayed hand (drag to reorder).
    func moveCard(_ card: Card, to index: Int) {
        var display = hand
        guard let from = display.firstIndex(of: card) else { return }
        let target = min(max(index, 0), display.count - 1)
        guard target != from else { return }
        display.remove(at: from)
        display.insert(card, at: target)
        let staged = stagedCards
        handOrder = display + me.hand.filter { staged.contains($0) }
    }

    var canUndo: Bool { isHumanTurn && state.phase == .play && !undoStack.isEmpty }

    func name(of seat: Int) -> String { seat == human ? String(localized: "You") : names[seat] ?? String(localized: "Player \(seat)") }

    /// Cards the winner played on their closing turn: melds laid, cards added or swapped in,
    /// and the final discard. Empty until the deal is over.
    var closingCards: Set<Card> {
        guard let winner = state.winner else { return [] }
        var cards = Set<Card>()
        for event in state.history.reversed() {
            switch event {
            case .drewStock(let p) where p == winner: return cards
            case .drewDiscard(let p, _) where p == winner: return cards
            case .melded(let p, let melds, _) where p == winner: cards.formUnion(melds.flatMap(\.cards))
            case .extended(let p, _, let c) where p == winner: cards.insert(c)
            case .swappedJoker(let p, _, let c, _) where p == winner: cards.insert(c)
            case .discarded(let p, let c) where p == winner: cards.insert(c)
            default: break
            }
        }
        return cards
    }

    /// Who laid each table meld (by table index), from the public history.
    var meldOwners: [Int] {
        state.history.flatMap { event -> [Int] in
            if case .melded(let player, let melds, _) = event { Array(repeating: player, count: melds.count) } else { [] }
        }
    }

    /// The line under the table: either status (what's happening — always shown) or a tip
    /// (what to do next — hidden when the player turns tips off).
    struct Prompt: Equatable {
        var text: String
        var isTip = false
        static func tip(_ text: String) -> Prompt { Prompt(text: text, isTip: true) }
    }

    var prompt: Prompt {
        switch state.phase {
        case .finished(let w):
            return Prompt(text: w == human ? String(localized: "You closed — you win!")
                          : w.map { String(localized: "\(name(of: $0)) closed and wins.") }
                          ?? String(localized: "No cards left — draw."))
        case _ where !isHumanTurn:
            return Prompt(text: String(localized: "\(name(of: state.current)) is playing…"))
        case .draw:
            if me.hasOpened { return .tip(String(localized: "Draw from the stock or take the discard.")) }
            if let top = state.topDiscard {
                return .tip(String(localized: "Draw from the stock, or take the \(top.description) if you can open with it."))
            }
            return .tip(String(localized: "Draw from the stock."))
        case .play:
            if let must = state.mustOpenWith, staged.isEmpty {
                return Prompt(text: String(localized: "You took the \(must.description): open with it this turn (or Undo)."))
            }
            if !staged.isEmpty {
                return me.hasOpened ? .tip(String(localized: "Lay down your sets & runs, or keep building."))
                    : Prompt(text: String(localized: "Opening: \(stagedPoints)/\(Rules.openingMinimum) points staged."))
            }
            if selected.count >= 3 { return .tip(String(localized: "Tap \(groupButtonTitle) to group the selected cards.")) }
            if selected.count == 1 {
                return .tip(me.hasOpened ? String(localized: "Discard it, or tap a set or run on the table to add it.")
                            : String(localized: "Tap the discard pile to discard it."))
            }
            return .tip(String(localized: "Select cards for a set or run, or one card to discard."))
        }
    }

    /// The group button names what the selection would make: all one rank (jokers aside) is a set.
    var groupButtonTitle: String {
        let ranks = Set(selected.compactMap { $0.face?.rank })
        return ranks.count == 1 ? String(localized: "Make set") : String(localized: "Make run")
    }

    // MARK: - Human actions

    func toggle(_ card: Card) {
        guard isHumanTurn, state.phase == .play else { return }
        if selected.contains(card) { selected.remove(card) } else { selected.insert(card) }
    }

    func tapStock() {
        guard isHumanTurn, state.phase == .draw else { return }
        _ = withAnimation(config.flight) { perform(.drawStock, undoable: false) }
        save()
    }

    func tapDiscardPile() {
        guard isHumanTurn else { return }
        switch state.phase {
        case .draw:
            // Undoable: the card was face up, so taking it back reveals nothing.
            _ = withAnimation(config.flight) { perform(.drawDiscard) }
            save()
        case .play:
            discardSelected()
        default:
            break
        }
    }

    /// Groups the selected cards into a staged meld, asking how to place jokers if ambiguous.
    func stageSelection() {
        var options: [Meld] = []
        for m in Meld.interpretations(of: Array(selected)) where !options.contains(m) { options.append(m) }
        switch options.count {
        case 0:
            flash(String(localized: "Those cards don't form a set or run."))
        case 1:
            staged.append(options[0])
            selected = []
        default:
            pendingChoice = MeldChoice(title: String(localized: "What does the joker stand for?"), purpose: .stage,
                                       options: options.sorted { $0.points > $1.points })
        }
    }

    func resolve(_ choice: MeldChoice, with meld: Meld) {
        pendingChoice = nil
        switch choice.purpose {
        case .stage:
            staged.append(meld)
            selected = []
        case .extend(let index, let card):
            if perform(.extend(meldIndex: index, card: card, result: meld)) { selected = [] }
        }
    }

    func cancelStaged() {
        staged = []
    }

    func layDown() {
        guard !staged.isEmpty else { return }
        if perform(.meld(staged)) { staged = [] }
    }

    /// With one card selected: swap it for a joker on that meld if possible, else extend it.
    func tapTableMeld(_ index: Int) {
        guard isHumanTurn, state.phase == .play, state.table.indices.contains(index) else { return }
        guard selected.count == 1, let card = selected.first else {
            flash(String(localized: "Select one card from your hand first."))
            return
        }
        let meld = state.table[index]
        if meld.replacingJoker(with: card) != nil {
            if perform(.swapJoker(meldIndex: index, card: card)) { selected = [] }
        } else if !meld.additions(of: card).isEmpty {
            let options = meld.additions(of: card)
            if options.count == 1 {
                if perform(.extend(meldIndex: index, card: card, result: options[0])) { selected = [] }
            } else {
                pendingChoice = MeldChoice(title: card.isJoker ? String(localized: "Where does the joker go?")
                                                                : String(localized: "Where does \(card.description) go?"),
                                           purpose: .extend(meldIndex: index, card: card), options: options)
            }
        } else {
            flash(meld.isSet ? String(localized: "\(card.description) doesn't fit that set.")
                             : String(localized: "\(card.description) doesn't fit that run."))
        }
    }

    func discardSelected() {
        guard selected.count == 1, let card = selected.first else {
            flash(String(localized: "Select exactly one card to discard."))
            return
        }
        guard staged.isEmpty else {
            flash(String(localized: "Lay down or cancel your staged sets & runs first."))
            return
        }
        let done = withAnimation(config.flight) { perform(.discard(card), undoable: false) }
        if done { turnSummaries = [] }   // a new round of computer turns starts
        if done {
            selected = []
            undoStack = []
            finishIfOver()
            save()
            runAI()
        }
    }

    func undo() {
        guard canUndo, let previous = undoStack.popLast() else { return }
        state = previous
        selected = []
        staged = []
        save()
    }

    func dismissMessage() { message = nil }

    @discardableResult
    private func perform(_ action: Action, undoable: Bool = true) -> Bool {
        do {
            let next = try state.applying(action)
            if undoable { undoStack.append(state) }
            state = next
            message = nil
            finishIfOver()
            return true
        } catch {
            flash(error.localizedMessage)
            return false
        }
    }

    /// Shows a message long enough to read (about 4–10 s by length); the ✕ dismisses it sooner.
    private func flash(_ text: String) {
        message = text
        messageTask?.cancel()
        let seconds = min(10, max(4, 2 + Double(text.count) * 0.06))
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    private func announce(_ a: Announcement) {
        withAnimation(.snappy) { announcement = a }
        announcementTask?.cancel()
        announcementTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut) { self?.announcement = nil }
        }
    }

    func dismissAnnouncement() { announcement = nil }

    // MARK: - AI turns

    func start() {
        if !isHumanTurn { runAI() }
    }

    func stop() {
        aiTask?.cancel()
        messageTask?.cancel()
        announcementTask?.cancel()
    }

    private func runAI() {
        aiTask?.cancel()
        aiTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.state.isFinished, self.state.current != self.human {
                await self.playAITurn(seat: self.state.current)
                self.save()
            }
            self?.thinkingSeat = nil
        }
    }

    private func playAITurn(seat: Int) async {
        guard let policy = policies[seat] else { return }
        thinkingSeat = seat
        try? await Task.sleep(for: config.aiStepDelay)

        // A resumed game can stop mid-turn, after the draw.
        var draw = Decision(actions: [], trace: [])
        var taken: Card?
        if state.phase == .draw {
            draw = await decide(policy, seat: seat, drawing: true)
            taken = draw.actions == [.drawDiscard] ? state.topDiscard : nil
            apply(draw, seat: seat, policy: policy)
        }
        guard !state.isFinished, !Task.isCancelled else { return }
        if let taken {
            // Easy to miss at full speed: announce it and give the human time to see it.
            announce(Announcement(seat: seat, text: String(localized: "\(name(of: seat)) took the \(taken.description) from the discard pile"),
                                  card: taken))
            try? await Task.sleep(for: config.aiStepDelay * 3)
        }
        try? await Task.sleep(for: config.aiStepDelay)

        let play = await decide(policy, seat: seat, drawing: false)
        for action in play.actions {
            guard !Task.isCancelled else { return }
            apply(Decision(actions: [action], trace: []), seat: seat, policy: policy)
            try? await Task.sleep(for: config.aiStepDelay)
        }
        turnSummaries.append(TurnSummary(seat: seat, text: Self.summary(
            name: name(of: seat), drew: !draw.actions.isEmpty, taken: taken, actions: play.actions,
            closed: state.winner == seat)))
        aiLog.append(AILogEntry(seat: seat, player: "\(name(of: seat)) (\(policy.name))", lines: draw.trace + play.trace))
        if aiLog.count > 60 { aiLog.removeFirst(aiLog.count - 60) }
    }

    /// "Matteo took the 7♥ from the discard pile, laid down a set and a run and discarded the K♥."
    /// Each part is translated whole; the list is joined in the current language.
    static func summary(name: String, drew: Bool, taken: Card?, actions: [Action], closed: Bool) -> String {
        var parts: [String] = []
        if drew {
            parts.append(taken.map { String(localized: "took the \($0.description) from the discard pile") }
                         ?? String(localized: "drew"))
        }
        var melds: [Meld] = [], added: [Card] = [], swapped: [Card] = []
        var discarded: Card?
        for action in actions {
            switch action {
            case .meld(let ms): melds += ms
            case .extend(_, let c, _): added.append(c)
            case .swapJoker(_, let c): swapped.append(c)
            case .discard(let c): discarded = c
            case .drawStock, .drawDiscard: break
            }
        }
        if !melds.isEmpty { parts.append(String(localized: "laid down \(Localized.melds(melds))")) }
        if added.count == 1 { parts.append(String(localized: "added the \(added[0].description) to the table")) }
        if added.count > 1 { parts.append(String(localized: "added \(added.count) cards to the table")) }
        if swapped.count == 1 { parts.append(String(localized: "swapped the \(swapped[0].description) for a joker")) }
        if swapped.count > 1 { parts.append(String(localized: "swapped \(swapped.count) cards for jokers")) }
        if let discarded {
            parts.append(closed ? String(localized: "discarded the \(discarded.description) and closed")
                                : String(localized: "discarded the \(discarded.description)"))
        } else if closed {
            parts.append(String(localized: "closed without discarding"))
        }
        let list = parts.isEmpty ? String(localized: "passed") : parts.formatted(.list(type: .and))
        return String(localized: "\(name) \(list).")
    }

    /// Runs the (possibly expensive) policy off the main actor.
    private func decide(_ policy: any TurnPolicy, seat: Int, drawing: Bool) async -> Decision {
        let view = state.view(for: seat)
        let rngIn = rng
        let (decision, rngOut) = await Task.detached(priority: .userInitiated) {
            var r = rngIn
            let d = drawing ? policy.draw(view, rng: &r) : policy.play(view, rng: &r)
            return (d, r)
        }.value
        rng = rngOut
        return decision
    }

    private func apply(_ decision: Decision, seat: Int, policy: any TurnPolicy) {
        for action in decision.actions {
            do {
                // Animated, so cards visibly travel between hands, piles and the table.
                try withAnimation(config.flight) { try state.apply(action) }
            } catch {
                // A policy emitting an illegal move is a bug; keep the game alive regardless.
                assertionFailure("\(policy.name) illegal move \(action): \(error)")
                if state.phase == .play, let card = state.legalDiscards.first { try? state.apply(.discard(card)) }
                if state.phase == .draw { try? state.apply(.drawStock) }
                return
            }
        }
        finishIfOver()
    }

    /// Plays turns for every seat with Medium (fast) without animation, then advances to the
    /// human's next draw. Runs synchronously at launch — for demos and layout screenshots only.
    private func prefill(turns: Int) {
        guard turns > 0 else { return }
        let policy = MediumPolicy()
        var r = rng
        var played = 0
        while !state.isFinished, played < turns || state.current != human {
            guard (try? AIDriver.playTurn(&state, policy: policy, rng: &r)) != nil else { break }
            played += 1
        }
        rng = r
    }
}

/// What one computer did on its turn, in words.
struct TurnSummary: Identifiable, Equatable {
    let id = UUID()
    let seat: Int
    let text: String
}
