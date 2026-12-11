/// Medium: exact solver on every candidate plan, scored by card-counting hand evaluation,
/// expected-value draw decision, and avoidance of discards that feed the next player.
public struct MediumPolicy: TurnPolicy {
    public let name = "Medium"
    /// Unseen cards sampled to estimate the value of a blind stock draw.
    public var stockSamples = 8
    /// How much a discard's danger weighs against hand progress.
    public var dangerWeight = 0.6
    /// Keep melds in hand after opening (see `PlanInput.holdMelds`).
    public var holdMelds = false
    /// Credit for holding a set (or run) of four, a spare for the closing discard
    /// (`HandEvaluator.quadBonus`). Measured neutral on win rate (50.8% over 600 games); it
    /// makes play more natural and slightly cuts "stuck with no discard" turns when holding melds.
    public var quadBonus = 0.3
    /// The same credit under the house rule (`RuleOptions.noPlayableDiscards`), where a meld
    /// of four or five is no spare: the card held back would play on the meld just laid.
    public var quadBonusHouseRule = 0.0
    /// Outs credit kept by a second loose copy of a card (`HandEvaluator.duplicateCredit`):
    /// none, so spare duplicates are thrown early (51–52% vs keeping them, 1000 games).
    public var duplicateCredit = 0.0
    /// Weighing of discards related to the next player's pickups: scaled by how close they are
    /// to closing, counting only pickups still in their hand. Neutral against the computer
    /// tiers (who rarely build around pickups); aimed at human opponents.
    public var pickupDanger: PickupDanger = {
        var d = PickupDanger()
        d.perCard = 0.5
        d.cap = 1.2
        d.byStage = true
        d.heldOnly = true
        return d
    }()

    public init() {}

    struct Scored {
        var plan: TurnPlan
        var distance: Double
        var danger: Double
        var value: Double { plan.closes ? -100 : distance + danger }
    }

    func scoredPlans(_ input: PlanInput, view: PlayerView, knowledge: Knowledge) -> [Scored] {
        var evaluator = HandEvaluator(knowledge)
        evaluator.quadBonus = view.rules.noPlayableDiscards ? quadBonusHouseRule : quadBonus
        evaluator.duplicateCredit = duplicateCredit
        let next = view.nextOpponent
        let picked = next.flatMap { (pickupDanger.heldOnly ? knowledge.known : knowledge.pickedUp)[$0.seat] } ?? []
        return Planner.plans(input).map { plan in
            Scored(plan: plan,
                   distance: plan.closes ? 0 : evaluator.distance(plan.remaining, opened: plan.opened),
                   danger: dangerWeight * discardDanger(plan.discard, table: plan.table, next: next, pickedUp: picked,
                                                         model: pickupDanger))
        }.sorted { $0.value < $1.value }
    }

    public func draw(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        guard view.canDrawDiscard, let top = view.topDiscard else {
            return Decision(actions: [.drawStock], trace: [view.hasOpened
                ? "Discard pile empty: draw from stock."
                : "Not opened, and the discard can't be part of an opening: draw from stock."])
        }
        let knowledge = Knowledge(view)
        let input = PlanInput(view, holdMelds: holdMelds)
        let best = { (i: PlanInput) in scoredPlans(i, view: view, knowledge: knowledge).first?.value ?? .infinity }

        let takeValue = best(input.with(extra: top, taken: true))
        let samples = knowledge.unseen.shuffled(using: &rng).prefix(stockSamples)
        let stockValue = samples.isEmpty ? .infinity
            : samples.map { best(input.with(extra: $0, taken: false)) }.reduce(0, +) / Double(samples.count)

        let show = { (v: Double) in v < -50 ? "close" : fmt(v) }
        let trace = "Taking \(top): best plan scores \(show(takeValue)); blind stock draw averages "
            + "\(show(stockValue)) over \(samples.count) unseen cards (lower is better)."
        if takeValue < stockValue - 0.15 {
            return Decision(actions: [.drawDiscard], trace: [trace, "Take the discard."])
        }
        return Decision(actions: [.drawStock], trace: [trace, "Draw from stock."])
    }

    public func play(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        let knowledge = Knowledge(view)
        let scored = scoredPlans(PlanInput(view, holdMelds: holdMelds), view: view, knowledge: knowledge)
        guard let best = scored.first else {
            return Decision(actions: [.discard(view.legalDiscards[0])], trace: ["No plan found; forced discard."])
        }
        var trace = ["Chose: \(best.plan.summary)."]
        if !best.plan.closes {
            trace.append("Leaves \(best.plan.remaining.count) cards, distance \(fmt(best.distance)), "
                + "discard danger \(fmt(best.danger)).")
        }
        for alt in scored.dropFirst().prefix(2) {
            trace.append("Alternative: discard \(alt.plan.discard) → \(fmt(alt.value)) "
                + "(distance \(fmt(alt.distance)) + danger \(fmt(alt.danger))).")
        }
        return Decision(actions: best.plan.allActions, trace: trace)
    }
}
