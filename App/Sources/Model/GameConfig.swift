import Foundation
import ScalaEngine

struct GameConfig: Hashable {
    var playerCount = 2
    var difficulty: Difficulty = .medium
    var seed = UInt64.random(in: 0...UInt64.max)
    var showReasoning = false
    /// Pause between AI actions so the human can follow them.
    var aiStepDelay: Duration = .milliseconds(550)
    /// Play this many turns automatically before handing control over (screenshots, demos).
    var prefillTurns = 0

    /// Launch arguments (also read via UserDefaults' argument domain), used by UI tests and
    /// screenshot runs: `-autostart YES -players 4 -difficulty hard -seed 7 -fastAI YES
    /// -prefillTurns 12 -showReasoning YES`.
    static func fromLaunchArguments() -> (config: GameConfig, autostart: Bool) {
        let d = UserDefaults.standard
        var c = GameConfig()
        if let p = d.object(forKey: "players") as? Int ?? Int(d.string(forKey: "players") ?? ""), (2...4).contains(p) {
            c.playerCount = p
        }
        if let s = d.string(forKey: "difficulty"), let diff = Difficulty(rawValue: s.lowercased()) {
            c.difficulty = diff
        }
        if let s = d.string(forKey: "seed"), let seed = UInt64(s) { c.seed = seed }
        if d.bool(forKey: "fastAI") { c.aiStepDelay = .milliseconds(30) }
        if d.bool(forKey: "showReasoning") { c.showReasoning = true }
        c.prefillTurns = d.integer(forKey: "prefillTurns")
        return (c, d.bool(forKey: "autostart"))
    }
}

extension Difficulty {
    var title: String { rawValue.capitalized }

    var blurb: String {
        switch self {
        case .easy: "Greedy and careless — makes mistakes."
        case .medium: "Exact meld search, counts cards, avoids feeding you."
        case .hard: "Holds melds back and simulates plausible futures."
        }
    }
}
