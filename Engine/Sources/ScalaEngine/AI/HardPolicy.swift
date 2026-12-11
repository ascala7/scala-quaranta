/// Hard: strategic static play plus Perfect-Information Monte Carlo on close calls.
///
/// Static layer: Medium's exact plan search with card counting, but it *holds melds*: it opens
/// with the cheapest qualifying melds and keeps the rest in hand until it can close, denying
/// opponents extension targets, jokers to swap, and information. (Worth ~58% vs Medium alone.)
///
/// Search layer: when several plans score within `closeCallMargin`, each is played out over
/// sampled "determinizations" — deals of the unseen cards into opponents' hands and the stock,
/// consistent with everything observed (including cards opponents are known to hold) — with
/// Medium-strength policies for a few rounds. The best average outcome, nudged by the static
/// score (`priorWeight`), wins.
///
/// Draws use the static EV estimate: simulating them measured worse (46% vs the static
/// policy), because uniformly sampled opponent hands understate what opponents collect.
public struct HardPolicy: TurnPolicy {
    public let name = "Hard"
    public var samples = 12
    public var candidates = 3
    /// Rollout length in full rounds before falling back to a heuristic score.
    public var horizonRounds = 3
    /// Plans scoring within this of Medium's favourite are simulated; others are dropped.
    public var closeCallMargin = 0.75
    /// Whether the draw choice is simulated too (otherwise Medium's EV estimate decides).
    public var simulateDraws = false
    public var simulatePlays = true
    /// Weight of Medium's static score relative to simulated win chance (per unit of
    /// Medium's distance). Keeps simulation from overriding knowledge it can't see, such as
    /// what opponents have been collecting.
    public var priorWeight = 0.4

    public init() {}

    public init(samples: Int, candidates: Int, horizonRounds: Int) {
        self.samples = samples
        self.candidates = candidates
        self.horizonRounds = horizonRounds
    }

    /// Hard's own static judgement: Medium's search, but holding melds back after opening.
    private var medium: MediumPolicy {
        var m = MediumPolicy()
        m.holdMelds = true
        return m
    }
    /// Inside simulations opponents play standard Medium and I play my static self, both with
    /// a smaller stock sample for speed.
    private var opponentRollout: MediumPolicy {
        var m = MediumPolicy()
        m.stockSamples = 3
        return m
    }
    private var myRollout: MediumPolicy {
        var m = medium
        m.stockSamples = 3
        return m
    }

    public func draw(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        guard view.canDrawDiscard, let top = view.topDiscard else {
            return Decision(actions: [.drawStock], trace: [view.hasOpened
                ? "Discard pile empty: draw from stock."
                : "Not opened, and the discard can't be part of an opening: draw from stock."])
        }
        if !simulateDraws { return medium.draw(view, rng: &rng) }
        let options: [(String, [Action])] = [("draw from stock", [.drawStock]), ("take \(top)", [.drawDiscard])]
        return choose(options, view: view, finishTurn: true, rng: &rng)
    }

    public func play(_ view: PlayerView, rng: inout SeededRNG) -> Decision {
        if !simulatePlays { return medium.play(view, rng: &rng) }
        let scored = medium.scoredPlans(PlanInput(view, holdMelds: medium.holdMelds), view: view, knowledge: Knowledge(view))
        if let close = scored.first(where: \.plan.closes) {
            return Decision(actions: close.plan.allActions, trace: ["Can close: \(close.plan.summary)."])
        }
        // Only plans Medium rates as close calls are worth simulating; clear losers are noise.
        let close = scored.prefix(candidates).filter { $0.value <= scored[0].value + closeCallMargin }
        let options = close.map { ($0.plan.summary, $0.plan.allActions) }
        let priors = close.map { -priorWeight * ($0.value - scored[0].value) }
        if options.count <= 1 {
            return Decision(actions: options.first?.1 ?? [.discard(view.legalDiscards[0])],
                            trace: ["Only one sensible plan: \(options.first?.0 ?? "forced discard")."])
        }
        return choose(options, priors: priors, view: view, finishTurn: false, rng: &rng)
    }

    /// Scores each option over the same set of determinizations (common random numbers).
    private func choose(_ options: [(String, [Action])], priors: [Double]? = nil, view: PlayerView,
                        finishTurn: Bool, rng: inout SeededRNG) -> Decision {
        let knowledge = Knowledge(view)
        var totals = [Double](repeating: 0, count: options.count)
        for _ in 0..<samples {
            let world = Self.determinize(view, knowledge: knowledge, rng: &rng)
            let seed = rng.next()
            for (i, option) in options.enumerated() {
                var g = world
                var r = SeededRNG(seed: seed)
                totals[i] += outcome(of: option.1, in: &g, seat: view.seat, finishTurn: finishTurn, rng: &r)
            }
        }
        let means = totals.indices.map { totals[$0] / Double(samples) + (priors?[$0] ?? 0) }
        let best = means.indices.max { means[$0] < means[$1] }!
        var trace = ["Simulated \(samples) plausible deals × \(options.count) options, "
            + "\(horizonRounds) rounds deep (score ≈ win chance):"]
        for i in options.indices.sorted(by: { means[$0] > means[$1] }) {
            trace.append("\(i == best ? "→" : "  ") \(options[i].0): \(percent(means[i]))")
        }
        return Decision(actions: options[best].1, trace: trace)
    }

    private func outcome(of actions: [Action], in g: inout GameState, seat: Int, finishTurn: Bool,
                         rng: inout SeededRNG) -> Double {
        do {
            for a in actions { try g.apply(a) }
            if finishTurn, !g.isFinished {
                for a in myRollout.play(g.view(for: seat), rng: &rng).actions { try g.apply(a) }
            }
            var turns = 0
            while !g.isFinished, turns < horizonRounds * g.playerCount {
                try AIDriver.playTurn(&g, policy: g.current == seat ? myRollout : opponentRollout, rng: &rng)
                turns += 1
            }
        } catch {
            assertionFailure("rollout hit illegal move: \(error)")
            return 0
        }
        if g.isFinished { return g.winner == seat ? 1 : (g.winner == nil ? 0.5 : 0) }
        let mine = Self.distance(g.players[seat])
        let theirs = g.players.indices.filter { $0 != seat }.map { Self.distance(g.players[$0]) }.min() ?? mine
        return min(0.95, max(0.05, 0.5 + 0.15 * (theirs - mine)))
    }

    /// Closeness-to-closing at a rollout leaf (same evaluator Medium uses, without counting).
    static func distance(_ p: GameState.Player) -> Double {
        HandEvaluator.naive.distance(p.hand, opened: p.hasOpened)
    }

    /// Samples a full game state consistent with `view`: unseen cards dealt at random into
    /// opponents' unknown hand slots, the rest becoming the stock.
    static func determinize(_ view: PlayerView, knowledge: Knowledge, rng: inout SeededRNG) -> GameState {
        var pool = knowledge.unseen.shuffled(using: &rng)
        let n = view.opponents.count + 1
        var players = [GameState.Player](repeating: .init(hand: []), count: n)
        players[view.seat] = .init(hand: view.hand, hasOpened: view.hasOpened)
        for o in view.opponents {
            let known = knowledge.known[o.seat] ?? []
            let unknown = max(0, o.handCount - known.count)
            players[o.seat] = .init(hand: known + pool.suffix(unknown), hasOpened: o.hasOpened)
            pool.removeLast(min(unknown, pool.count))
        }
        assert(pool.count == view.stockCount, "unseen cards don't match stock size")
        var g = GameState(players: players, stock: pool, discardPile: view.discardPile, table: view.table,
                          current: view.current, phase: view.phase, turnNumber: view.turnNumber, seed: rng.next(),
                          rules: view.rules)
        g.takenFromDiscard = view.takenFromDiscard
        return g
    }
}
