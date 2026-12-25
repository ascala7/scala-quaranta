import Foundation
import ScalaEngine

/// Everything needed to pick a game back up exactly where it was left.
struct SavedGame: Codable {
    var config: GameConfig
    var state: GameState
    /// The computers' random-number stream, so they play on exactly as they would have.
    var aiRNG: SeededRNG
    var handOrder: [Card]
    var handSort: HandSort
    var savedAt: Date
    /// The positions Undo steps back through this turn (taking the discard, laying down). Absent in
    /// saves from 1.0, which loads as nil.
    var undoStack: [GameState]? = nil
}

/// The in-progress game, as one JSON file in Application Support.
enum GameStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("current-game.json")
    }

    static func save(_ game: SavedGame) {
        guard let data = try? JSONEncoder().encode(game) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// The saved game, if there is one still in progress.
    static func load() -> SavedGame? {
        guard let data = try? Data(contentsOf: url),
              let game = try? JSONDecoder().decode(SavedGame.self, from: data),
              !game.state.isFinished else { return nil }
        return game
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}

/// The human's record across all games.
struct PlayerStats: Codable, Equatable {
    struct Record: Codable, Equatable {
        var played = 0
        var wins = 0
    }

    var played = 0
    var wins = 0
    /// Games in which you opened (laid your first 40+ points).
    var openings = 0
    /// Melds you laid on the table, opening melds included.
    var melds = 0
    /// Jokers you put on the table, in new melds or added to existing ones.
    var jokers = 0
    /// Played / won per difficulty (keyed by `Difficulty.rawValue`).
    var byDifficulty: [String: Record] = [:]

    var winRate: Double { played == 0 ? 0 : Double(wins) / Double(played) }

    /// Adds one game (finished, or abandoned — which counts as a loss) from its history.
    mutating func record(_ state: GameState, seat: Int, difficulty: Difficulty) {
        let won = state.winner == seat
        played += 1
        if won { wins += 1 }
        var r = byDifficulty[difficulty.rawValue] ?? Record()
        r.played += 1
        if won { r.wins += 1 }
        byDifficulty[difficulty.rawValue] = r
        for event in state.history {
            switch event {
            case .melded(let p, let ms, let opening) where p == seat:
                if opening { openings += 1 }
                melds += ms.count
                jokers += ms.reduce(0) { $0 + $1.jokerCount }
            case .extended(let p, _, let card) where p == seat && card.isJoker:
                jokers += 1
            default:
                break
            }
        }
    }
}

enum StatsStore {
    private static let key = "stats.v1"

    static func load() -> PlayerStats {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stats = try? JSONDecoder().decode(PlayerStats.self, from: data) else { return PlayerStats() }
        return stats
    }

    static func save(_ stats: PlayerStats) {
        if let data = try? JSONEncoder().encode(stats) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func record(_ state: GameState, seat: Int, difficulty: Difficulty) {
        var s = load()
        s.record(state, seat: seat, difficulty: difficulty)
        save(s)
    }
}
