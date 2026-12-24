import Foundation
import SwiftUI
import ScalaEngine

struct GameConfig: Hashable, Codable {
    var playerCount = 2
    var difficulty: Difficulty = .medium
    var seed = UInt64.random(in: 0...UInt64.max)
    var showReasoning = false
    /// Pause between AI actions so the human can follow them.
    var aiStepDelay: Duration = .milliseconds(900)
    /// How long a card takes to fly between places (draws, discards, melds).
    var flightSeconds = 0.75
    /// Save the game and record stats (off for scripted launches, so tests don't leave data).
    var persist = true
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
        if d.bool(forKey: "fastAI") {
            c.aiStepDelay = .milliseconds(30)
            c.flightSeconds = 0.3
        }
        // Scripted launches don't touch the real saved game or stats.
        c.persist = !d.bool(forKey: "autostart")
        if Settings.developerMode, d.bool(forKey: "showReasoning") { c.showReasoning = true }
        c.prefillTurns = d.integer(forKey: "prefillTurns")
        return (c, d.bool(forKey: "autostart"))
    }
}

extension Difficulty {
    var title: String { rawValue.capitalized }

    var blurb: String {
        switch self {
        case .easy: "Greedy and careless — makes mistakes."
        case .medium: "Finds the best sets and runs, counts cards, avoids feeding you."
        case .hard: "Holds sets and runs back and simulates plausible futures."
        }
    }
}

extension GameConfig {
    /// The animation used when cards move between places.
    var flight: Animation { .easeInOut(duration: flightSeconds) }
}

/// App-wide preferences (UserDefaults keys for `@AppStorage`).
/// Card size steps for the table and the hand (scales the default layout).
enum CardSize: String, CaseIterable, Identifiable {
    case small, medium, large, extraLarge

    var id: Self { self }
    var scale: CGFloat {
        switch self {
        case .small: 0.85
        case .medium: 1
        case .large: 1.2
        case .extraLarge: 1.4
        }
    }
    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "Extra large"
        }
    }
    var short: String {
        switch self {
        case .small: "S"
        case .medium: "M"
        case .large: "L"
        case .extraLarge: "XL"
        }
    }
}

enum Settings {
    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif

    /// Developer options (the AI reasoning ticker and log): a switch in Debug builds only, off by
    /// default; Release builds never show them. Launch argument: `-developerMode YES`.
    static let developerModeKey = "developerMode"
    static var developerMode: Bool {
        isDebugBuild && UserDefaults.standard.bool(forKey: developerModeKey)
    }

    static let showTipsKey = "showTips"
    /// A line per computer turn under the table (default on).
    static let showTurnSummariesKey = "showTurnSummaries"
    static let tableCardSizeKey = "tableCardSize"
    static let handCardSizeKey = "handCardSize"
    /// Table cards default a step up from the original layout (they were hard to read).
    static let defaultTableCardSize = CardSize.large
    static let defaultHandCardSize = CardSize.medium
    /// House rule: no discarding a card that plays on the table, even after opening, except the last
    /// card in hand, whose discard closes (default on).
    /// Read when a game is dealt; each game keeps its rule in its saved state. Also a launch
    /// argument: `-noPlayableDiscards NO` plays the base rules.
    static let noPlayableDiscardsKey = "noPlayableDiscards"

    static var rules: RuleOptions {
        let d = UserDefaults.standard
        return RuleOptions(noPlayableDiscards: d.object(forKey: noPlayableDiscardsKey) == nil
                           || d.bool(forKey: noPlayableDiscardsKey))
    }
}
