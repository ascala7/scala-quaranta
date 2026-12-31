/// A complete play phase: melds / extensions / swaps, then a discard — or, closing without a
/// discard (`RuleOptions.closeWithoutDiscard`), no discard at all (`discard` nil).
struct TurnPlan: Sendable {
    var actions: [Action] = []
    var discard: Card?
    /// Hand left after the discard (empty = this plan closes and wins).
    var remaining: [Card]
    var table: [Meld]
    var opened: Bool
    var laid: [Meld] = []
    var extensions: [Card] = []
    var swaps: [Card] = []

    var allActions: [Action] { actions + (discard.map { [.discard($0)] } ?? []) }
    var closes: Bool { remaining.isEmpty }

    var summary: String {
        var parts: [String] = []
        if !laid.isEmpty { parts.append("lay \(laid.map(\.description).joined(separator: " "))") }
        if !extensions.isEmpty { parts.append("add \(extensions.map(\.description).joined(separator: " "))") }
        if !swaps.isEmpty { parts.append("swap \(swaps.map(\.description).joined(separator: " ")) for jokers") }
        if let discard {
            parts.append(closes ? "discard \(discard) and CLOSE" : "discard \(discard)")
        } else {
            parts.append("CLOSE without discarding")
        }
        return parts.joined(separator: ", ")
    }
}

/// The parts of a position a turn plan depends on.
struct PlanInput: Sendable {
    var hand: [Card]
    var hasOpened: Bool
    var table: [Meld]
    var takenFromDiscard: Card?
    var allowJokerSwaps = true
    /// Lay only the cheapest qualifying opening and keep further melds in hand until closing,
    /// denying opponents places to dump cards and jokers to swap.
    var holdMelds = false
    /// Taken from the discard pile before opening: the opening must use it.
    var mustOpenWith: Card?
    var rules: RuleOptions = .base

    init(_ view: PlayerView, allowJokerSwaps: Bool = true, holdMelds: Bool = false) {
        hand = view.hand
        hasOpened = view.hasOpened
        table = view.table
        takenFromDiscard = view.takenFromDiscard
        mustOpenWith = view.mustOpenWith
        rules = view.rules
        self.allowJokerSwaps = allowJokerSwaps
        self.holdMelds = holdMelds
    }

    func with(extra card: Card, taken: Bool) -> PlanInput {
        var p = self
        p.hand.append(card)
        p.takenFromDiscard = taken ? card : nil
        p.mustOpenWith = taken && !hasOpened ? card : nil
        return p
    }
}

enum Planner {
    /// Discards worth considering: one card per face among the cards the solver can't meld,
    /// widened to the whole hand when nearly everything melds (so closing lines are found).
    /// Jokers only if nothing else is possible.
    static func candidateDiscards(_ hand: [Card]) -> [Card] {
        let deadwood = MeldSolver.solve(hand, objective: .maximizeCardsMelded).deadwood
        let pool = deadwood.count <= 1 ? hand : deadwood
        var seen = Set<Int>()
        let naturals = pool.filter { c in c.face.map { seen.insert($0.index).inserted } ?? false }
        return naturals.isEmpty ? Array(pool.prefix(1)) : naturals
    }

    /// Builds the best-effort plan that ends by discarding `discard`: open/lay everything the
    /// solver melds, then greedily extend table melds and swap out jokers. Nil if the discard
    /// would be illegal afterwards. With `discard` nil, the plan must meld the whole hand and
    /// close without a discard (only when `closeWithoutDiscard` allows it).
    static func plan(_ input: PlanInput, discard: Card?, hold: Bool = false) -> TurnPlan? {
        var hand = input.hand
        if let discard {
            guard let i = hand.firstIndex(of: discard) else { return nil }
            hand.remove(at: i)
        } else if !input.rules.closeWithoutDiscard {
            return nil
        }
        var plan = TurnPlan(discard: discard, remaining: hand, table: input.table, opened: input.hasOpened)
        /// House rule: every melding step must leave `discard` legal (the engine checks after
        /// each action), so skip steps that would make it play on the table — unless the step
        /// leaves `discard` as the only card (`left` == 0 others), when discarding it closes.
        /// `rest`: the cards still held after the step, `discard` aside. With no discard planned
        /// (closing by melding everything), each step must still leave some legal discard, as
        /// the engine checks — or no cards at all.
        func keepsDiscard(_ table: [Meld], rest: [Card]) -> Bool {
            guard input.rules.noPlayableDiscards else { return true }
            guard let discard else {
                return rest.isEmpty || rest.contains {
                    TurnRules.canDiscardAfterMelding($0, table: table, takenFromDiscard: input.takenFromDiscard,
                                                     rules: input.rules, closing: rest.count == 1)
                }
            }
            return TurnRules.canDiscardAfterMelding(discard, table: table, takenFromDiscard: input.takenFromDiscard,
                                                    rules: input.rules, closing: rest.isEmpty)
        }

        func lay() -> Bool {
            guard !plan.remaining.isEmpty else { return false }
            var p = MeldSolver.solve(plan.remaining, objective: .maximizeCardsMelded)
            guard !p.melds.isEmpty else { return false }
            var melds = p.melds
            if !plan.opened, let must = input.mustOpenWith {
                guard let q = MeldSolver.bestOpening(plan.remaining, including: must) else { return false }
                melds = hold ? cheapestOpening(q.melds, using: must) : q.melds
            } else if !plan.opened {
                if p.meldPoints < Rules.openingMinimum {
                    p = MeldSolver.solve(plan.remaining, objective: .maximizeMeldPoints)
                    guard p.meldPoints >= Rules.openingMinimum else { return false }
                    melds = p.melds
                }
                if hold { melds = cheapestOpening(p.melds) }
            } else if hold {
                return false
            }
            let used = Set(melds.flatMap(\.cards))
            guard keepsDiscard(plan.table + melds, rest: plan.remaining.filter { !used.contains($0) })
            else { return false }
            plan.opened = true
            plan.actions.append(.meld(melds))
            plan.table += melds
            plan.laid += melds
            plan.remaining.removeAll { used.contains($0) }
            return true
        }

        /// Cards not part of any meld still held (all of `remaining` when laying everything).
        func loose() -> [Card] {
            hold ? MeldSolver.solve(plan.remaining, objective: .maximizeCardsMelded).deadwood : plan.remaining
        }

        func tableStep() -> Bool {
            guard plan.opened else { return false }
            // Jokers stay in hand (flexible, and a joker on the table can be swapped away by
            // an opponent) unless they are all that's left.
            let free = loose()
            let onlyJokers = plan.remaining.allSatisfy(\.isJoker)
            for card in free where !card.isJoker || onlyJokers {
                for m in plan.table.indices {
                    if let result = plan.table[m].additions(of: card).first(where: { r in
                        var t = plan.table; t[m] = r; return keepsDiscard(t, rest: plan.remaining.filter { $0 != card })
                    }) {
                        plan.actions.append(.extend(meldIndex: m, card: card, result: result))
                        plan.table[m] = result
                        plan.remaining.removeAll { $0 == card }
                        plan.extensions.append(card)
                        return true
                    }
                }
            }
            guard input.allowJokerSwaps else { return false }
            for card in free where !card.isJoker {
                for m in plan.table.indices {
                    if let (meld, joker) = plan.table[m].replacingJoker(with: card),
                       keepsDiscard({ var t = plan.table; t[m] = meld; return t }(),
                                    rest: plan.remaining.filter { $0 != card } + [joker]) {
                        plan.actions.append(.swapJoker(meldIndex: m, card: card))
                        plan.table[m] = meld
                        plan.remaining.removeAll { $0 == card }
                        plan.remaining.append(joker)
                        plan.swaps.append(card)
                        return true
                    }
                }
            }
            return false
        }

        for _ in 0..<40 {
            guard lay() || tableStep() else { break }
        }

        if input.mustOpenWith != nil, !plan.opened { return nil }
        guard let discard else { return plan.remaining.isEmpty ? plan : nil }
        let legal = TurnRules.legalDiscards(hand: plan.remaining + [discard], hasOpened: plan.opened,
                                            table: plan.table, takenFromDiscard: input.takenFromDiscard,
                                            rules: input.rules, melded: !plan.actions.isEmpty)
        return legal.contains(discard) ? plan : nil
    }

    static func plans(_ input: PlanInput) -> [TurnPlan] {
        func build(_ d: Card) -> [TurnPlan] {
            guard let all = plan(input, discard: d) else { return [] }
            // Holding only differs until the close; a closing line always lays everything.
            guard input.holdMelds, !all.closes, let held = plan(input, discard: d, hold: true) else { return [all] }
            return [held]
        }
        // Laying down every card closes with no discard, when the rule allows it.
        if let out = plan(input, discard: nil) { return [out] }
        let plans = candidateDiscards(input.hand).flatMap(build)
        if !plans.isEmpty { return plans }
        // Every heuristic candidate was illegal (e.g. unopened and all playable): try everything.
        return input.hand.flatMap(build)
    }

    /// The subset of `melds` reaching the opening minimum with the fewest cards exposed.
    /// With `using`, only subsets containing that card qualify.
    static func cheapestOpening(_ melds: [Meld], using card: Card? = nil) -> [Meld] {
        guard melds.count <= 12 else { return melds }
        var best = melds
        for mask in 1..<(1 << melds.count) {
            let subset = melds.indices.filter { mask & (1 << $0) != 0 }.map { melds[$0] }
            guard subset.reduce(0, { $0 + $1.points }) >= Rules.openingMinimum else { continue }
            if let card, !subset.contains(where: { $0.cards.contains(card) }) { continue }
            let cards = subset.reduce(0) { $0 + $1.count }, bestCards = best.reduce(0) { $0 + $1.count }
            if cards < bestCards || (cards == bestCards && subset.count < best.count) { best = subset }
        }
        return best
    }
}

// MARK: - Evaluation

/// Estimates how far a hand is from closing. Lower is better; roughly "cards still to get rid
/// of", discounted for cards likely to become part of a meld given the unseen cards.
struct HandEvaluator: Sendable {
    /// Unseen copies per face (index 52 = jokers). Without card counting, assume all unseen.
    var unseen: [Int]
    /// Distance credit for holding a meld of four or more while cards remain to be placed, as
    /// real players do: three-of-a-kind plus a pair can never close in one draw (drawing the
    /// third card melds everything, leaving nothing to discard), while four-of-a-kind plus a
    /// pair can (lay three of the four, discard the fourth).
    var quadBonus = 0.0
    /// How much of its outs a second loose copy of the same card keeps (1 = counted in full,
    /// as if each copy had its own partners; 0 = none). Two loose copies compete for the same
    /// partners, so players throw one away — unless the copies have different partners and so
    /// could end up in separate melds (e.g. 7♥ 7♥ with 8♥ and with 7♠), which keeps full credit.
    var duplicateCredit = 1.0
    /// Added to a redundant copy so it goes before an otherwise equally useless single card.
    static let duplicateTieBreak = 0.05

    static let naive = HandEvaluator(unseen: Array(repeating: 2, count: 52) + [4])

    init(unseen: [Int]) { self.unseen = unseen }
    init(_ knowledge: Knowledge) { unseen = knowledge.unseenCount }

    func distance(_ cards: [Card], opened: Bool) -> Double {
        if cards.isEmpty { return 0 }
        let p = MeldSolver.solve(cards, objective: .maximizeCardsMelded)
        var cost = 0.0
        var seen = Set<Face>()
        for x in p.deadwood {
            guard let f = x.face else { cost += 0.35; continue }
            let credit = min(0.75, 0.09 * Double(outs(x, among: p.deadwood)))
            if seen.insert(f).inserted || duplicateCredit >= 1 || Self.fitsTwoMelds(f, among: p.deadwood) {
                cost += 1 - credit
            } else {
                cost += 1 - credit * duplicateCredit + Self.duplicateTieBreak
            }
        }
        if quadBonus > 0, !p.deadwood.isEmpty, p.melds.contains(where: { $0.count >= 4 }) {
            cost -= quadBonus
        }
        if !opened {
            let points = p.meldPoints >= Rules.openingMinimum
                ? p.meldPoints
                : MeldSolver.solve(cards, objective: .maximizeMeldPoints).meldPoints
            if points < Rules.openingMinimum {
                cost += 1 + Double(Rules.openingMinimum - points) / 20
            }
        }
        return cost
    }

    /// Whether two copies of `f` could grow into two different melds: they have partners
    /// pointing different ways (a set partner and a sequence partner, or sequence partners on
    /// both sides).
    static func fitsTwoMelds(_ f: Face, among pool: [Card]) -> Bool {
        let partners = Set(pool.compactMap(\.face).filter { related($0, f) })
        let setPartner = partners.contains { $0.rank == f.rank }
        let runPartners = partners.filter { $0.suit == f.suit && $0.rank != f.rank }
        let below = runPartners.contains { p in sequenceValues(p.rank).contains { v in sequenceValues(f.rank).contains { v < $0 } } }
        let above = runPartners.contains { p in sequenceValues(p.rank).contains { v in sequenceValues(f.rank).contains { v > $0 } } }
        return (setPartner && !runPartners.isEmpty) || (below && above)
    }

    /// Unseen cards that would turn `x` plus one partner from `pool` into a 3-card meld.
    func outs(_ x: Card, among pool: [Card]) -> Int {
        guard let fx = x.face else { return 0 }
        var total = 0
        for z in pool where z != x {
            guard let fz = z.face, fz != fx else { continue }
            if fz.rank == fx.rank {
                total += Suit.allCases
                    .filter { $0 != fx.suit && $0 != fz.suit }
                    .reduce(0) { $0 + unseen[Face(fx.rank, $1).index] }
            } else if fz.suit == fx.suit {
                var best = 0
                for vx in sequenceValues(fx.rank) {
                    for vz in sequenceValues(fz.rank) {
                        let lo = min(vx, vz), hi = max(vx, vz)
                        let needed: [Int] = switch hi - lo {
                        case 1: [lo - 1, hi + 1]
                        case 2: [lo + 1]
                        default: []
                        }
                        best = max(best, needed.filter { (1...14).contains($0) }
                            .reduce(0) { $0 + unseen[Face(suit: fx.suit, sequenceValue: $1).index] })
                    }
                }
                total += best
            }
        }
        // Any joker also completes a pair.
        let hasPartner = pool.contains { z in z != x && z.face.map { related($0, fx) } == true }
        return total + (hasPartner ? unseen[52] : 0)
    }

    /// Number of other cards in `pool` that could share a meld with `x`.
    static func connections(_ x: Card, in pool: [Card]) -> Int {
        guard let fx = x.face else { return 3 }
        return pool.filter { z in z != x && z.face.map { related($0, fx) } == true }.count
    }
}

func sequenceValues(_ r: Rank) -> [Int] { r == .ace ? [1, 14] : [r.rawValue] }

/// Same rank in a different suit, or same suit within two steps.
func related(_ a: Face, _ b: Face) -> Bool {
    if a == b { return false }
    if a.rank == b.rank { return true }
    guard a.suit == b.suit else { return false }
    return sequenceValues(a.rank).contains { va in sequenceValues(b.rank).contains { abs(va - $0) <= 2 } }
}

/// How a discard's relation to the next player's discard-pile pickups is weighed.
public struct PickupDanger: Sendable {
    /// Danger per pickup the card could form a set or sequence with.
    public var perCard = 0.35
    public var cap = 0.7
    /// Scale by how close the next player is to closing: mild early, strong late.
    public var byStage = false
    /// Only pickups still in their hand count (melded ones are covered by table-extension danger).
    public var heldOnly = false

    public init() {}

    func stageFactor(handCount: Int) -> Double {
        byStage ? min(1.6, max(0.4, 0.4 + Double(12 - handCount) * 0.12)) : 1
    }
}

/// How much discarding `card` helps the next player, who alone gets first claim on it.
func discardDanger(_ card: Card, table: [Meld], next: PlayerView.Opponent?, pickedUp: [Card],
                   model: PickupDanger = PickupDanger()) -> Double {
    // Unopened players can take a discard only to open with it: rare enough to ignore.
    guard let next, next.hasOpened else { return 0 }
    if card.isJoker { return 3 }
    var danger = table.contains { $0.accepts(card) } ? 0.9 : 0
    if let f = card.face {
        let related = pickedUp.filter { $0.face.map { related($0, f) } == true }.count
        danger += min(model.cap, model.perCard * Double(related)) * model.stageFactor(handCount: next.handCount)
    }
    return danger
}

extension PlayerView {
    var nextOpponent: Opponent? {
        let n = opponents.count + 1
        return opponents.first { $0.seat == (seat + 1) % n }
    }

}

/// Two-decimal formatting for traces (the engine avoids Foundation).
func fmt(_ v: Double) -> String {
    if v.isInfinite { return "∞" }
    return "\((v * 100).rounded() / 100)"
}

func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
