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
    var title: String {
        switch self {
        case .easy: String(localized: "Easy")
        case .medium: String(localized: "Medium")
        case .hard: String(localized: "Hard")
        }
    }

    var blurb: String {
        switch self {
        case .easy: String(localized: "Greedy and careless — makes mistakes.")
        case .medium: String(localized: "Finds the best sets and runs, counts cards, avoids feeding you.")
        case .hard: String(localized: "Holds sets and runs back and simulates plausible futures.")
        }
    }
}

extension GameConfig {
    /// The animation used when cards move between places.
    var flight: Animation { .easeInOut(duration: flightSeconds) }
}

/// App-wide preferences (UserDefaults keys for `@AppStorage`).
/// Card size steps for the table and the hand (scales the default layout).
/// Card size settings. Version 1.1 shifted the names down a step (1.0's Small is now Extra small,
/// its Medium is Small, and so on) and added a bigger Extra large; `Settings.migrateCardSizes()`
/// keeps a player's cards the size they were.
enum CardSize: String, CaseIterable, Identifiable {
    case extraSmall, small, medium, large, extraLarge

    var id: Self { self }
    var scale: CGFloat {
        switch self {
        case .extraSmall: 0.85
        case .small: 1
        case .medium: 1.2
        case .large: 1.4
        case .extraLarge: 1.7
        }
    }
    var title: String {
        switch self {
        case .extraSmall: String(localized: "Extra small")
        case .small: String(localized: "Small")
        case .medium: String(localized: "Medium")
        case .large: String(localized: "Large")
        case .extraLarge: String(localized: "Extra large")
        }
    }
    var short: String {
        switch self {
        case .extraSmall: "XS"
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
    /// Same physical sizes as 1.0's defaults (its Large table and Medium hand cards).
    static let defaultTableCardSize = CardSize.medium
    static let defaultHandCardSize = CardSize.small

    /// 1.1 renamed the sizes a step down (see `CardSize`). A size saved by 1.0 under its old name
    /// is rewritten once to the name that now has that scale, so nobody's cards change size. Reads
    /// the app's saved settings only, never launch arguments (UI tests pass the new names).
    static func migrateCardSizes() {
        let d = UserDefaults.standard
        let migratedKey = "cardSizesV2"
        guard !d.bool(forKey: migratedKey) else { return }
        let saved = Bundle.main.bundleIdentifier.flatMap { d.persistentDomain(forName: $0) } ?? [:]
        let renamed = ["small": CardSize.extraSmall, "medium": .small, "large": .medium, "extraLarge": .large]
        for key in [tableCardSizeKey, handCardSizeKey] {
            if let old = saved[key] as? String, let new = renamed[old] { d.set(new.rawValue, forKey: key) }
        }
        d.set(true, forKey: migratedKey)
    }
    /// House rule: no discarding a card that plays on the table, even after opening, except the last
    /// card in hand, whose discard closes (default on).
    /// Read when a game is dealt; each game keeps its rule in its saved state. Also a launch
    /// argument: `-noPlayableDiscards NO` plays the base rules.
    static let noPlayableDiscardsKey = "noPlayableDiscards"
    /// House rule: you may lay down or add your last card to close, with no discard (default on).
    /// Read when a game is dealt, like the rule above; launch argument `-closeWithoutDiscard NO`.
    static let closeWithoutDiscardKey = "closeWithoutDiscard"

    /// Forgets the player's settings (UI tests only, see the app's init): card sizes, tips,
    /// turn summaries and rules go back to their defaults.
    static func resetToDefaults() {
        for key in [tableCardSizeKey, handCardSizeKey, showTipsKey, showTurnSummariesKey, noPlayableDiscardsKey,
                    closeWithoutDiscardKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static var rules: RuleOptions {
        let d = UserDefaults.standard
        func on(_ key: String) -> Bool { d.object(forKey: key) == nil || d.bool(forKey: key) }
        return RuleOptions(noPlayableDiscards: on(noPlayableDiscardsKey),
                           closeWithoutDiscard: on(closeWithoutDiscardKey))
    }
}
