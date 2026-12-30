/// Greedy, rule-of-thumb play: meld whatever the solver finds, dump the highest loose card.
/// With `mistakeRate > 0` it sometimes throws a random card and overlooks useful discards —
/// that's the Easy opponent. With no mistakes it's the fast rollout policy used by Hard.
struct GreedyPolicy: TurnPolicy {
    var name = "Greedy"
    /// Chance of discarding a random candidate instead of the heuristic choice.
    var mistakeRate = 0.0
    /// Chance of noticing that the discard-pile card is useful.
    var noticeRate = 1.0
    var allowJokerSwaps = true

    func draw(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        guard view.canDrawDiscard, let top = view.topDiscard else {
            return Decision(actions: [.drawStock], trace: [view.hasOpened
                ? "Discard pile empty: draw from stock."
                : "Not opened, and the discard can't be part of an opening: draw from stock."])
        }
        let before = MeldSolver.solve(view.hand, objective: .maximizeCardsMelded).meldedCardCount
        let after = MeldSolver.solve(view.hand + [top], objective: .maximizeCardsMelded).meldedCardCount
        let extendsTable = view.table.contains { $0.accepts(top) }
        let opens = !view.hasOpened   // only offered when it makes an opening possible
        let useful = after > before || extendsTable || opens
        if useful, Double.random(in: 0..<1, using: &rng) < noticeRate {
            return Decision(actions: [.drawDiscard], trace: [
                "\(top) on the discard pile " + (opens ? "lets me open" : extendsTable ? "fits a set or run on the table" : "completes a set or run") + ": take it."])
        }
        return Decision(actions: [.drawStock], trace: [useful
            ? "Overlooked \(top) on the discard pile; draw from stock."
            : "\(top) doesn't help: draw from stock."])
    }

    func play(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        let plans = Planner.plans(PlanInput(view, allowJokerSwaps: allowJokerSwaps))
        guard !plans.isEmpty else {
            // Unreachable in practice: legalDiscards is never empty.
            return Decision(actions: [.discard(view.legalDiscards[0])], trace: ["No plan found; forced discard."])
        }
        if let close = plans.first(where: \.closes) {
            return Decision(actions: close.allActions, trace: ["Can close: \(close.summary)."])
        }
        if Double.random(in: 0..<1, using: &rng) < mistakeRate, let pick = plans.randomElement(using: &rng) {
            return Decision(actions: pick.allActions, trace: ["(careless) \(pick.summary)."])
        }
        // Fewest cards left; then keep cards that connect to others; then dump high cards.
        let best = plans.min { a, b in
            func key(_ p: TurnPlan) -> (Int, Int, Int) {
                guard let d = p.discard else { return (p.remaining.count, 0, 0) }
                return (p.remaining.count, HandEvaluator.connections(d, in: p.remaining), -d.handValue)
            }
            let ka = key(a), kb = key(b)
            return ka < kb
        }!
        return Decision(actions: best.allActions, trace: [
            "\(best.summary); \(best.remaining.count) cards left, \(best.discard.map(String.init(describing:)) ?? "nothing") connects to nothing useful."])
    }
}

/// Easy: greedy heuristics, no card counting, and regular mistakes.
public struct EasyPolicy: TurnPolicy {
    public let name = "Easy"
    var greedy = GreedyPolicy(name: "Easy", mistakeRate: 0.25, noticeRate: 0.6, allowJokerSwaps: false)

    public init() {}

    public func draw(_ view: PlayerView, rng: inout SeededRNG) -> Decision { greedy.draw(view, rng: &rng) }
    public func play(_ view: PlayerView, rng: inout SeededRNG) -> Decision { greedy.play(view, rng: &rng) }
}
