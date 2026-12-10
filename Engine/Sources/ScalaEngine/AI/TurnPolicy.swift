/// One step of an AI turn: the actions to apply plus a human-readable explanation.
public struct Decision: Sendable, Hashable {
    public var actions: [Action]
    public var trace: [String]

    public init(actions: [Action], trace: [String]) {
        self.actions = actions
        self.trace = trace
    }
}

/// A computer player. Policies see only a `PlayerView` (no peeking), are deterministic given
/// the RNG, and explain every move.
///
/// A turn is two decisions because the drawn card is unknown until drawn:
/// `draw` returns exactly one draw action; `play` returns melds/extensions/swaps ending in a
/// discard.
public protocol TurnPolicy: Sendable {
    var name: String { get }
    func draw(_ view: PlayerView, rng: inout SeededRNG) -> Decision
    func play(_ view: PlayerView, rng: inout SeededRNG) -> Decision
}

public enum Difficulty: String, CaseIterable, Sendable, Codable {
    case easy, medium, hard

    public func makePolicy() -> any TurnPolicy {
        switch self {
        case .easy: EasyPolicy()
        case .medium: MediumPolicy()
        case .hard: HardPolicy()
        }
    }
}

public enum AIDriver {
    /// Plays the current player's whole turn with `policy`. Throws if the policy emits an
    /// illegal action — that is always a bug, and tests rely on it surfacing.
    @discardableResult
    public static func playTurn(_ state: inout GameState, policy: any TurnPolicy,
                                rng: inout SeededRNG) throws(RuleViolation) -> [Decision] {
        let seat = state.current
        let draw = policy.draw(state.view(for: seat), rng: &rng)
        for a in draw.actions { try state.apply(a) }
        guard !state.isFinished else { return [draw] }
        let play = policy.play(state.view(for: seat), rng: &rng)
        for a in play.actions { try state.apply(a) }
        return [draw, play]
    }
}
