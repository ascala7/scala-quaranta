import SwiftUI
import ScalaEngine

@main
struct ScalaQuarantaApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

/// Splash → home → table. The game in progress is saved as it goes and can be resumed from home.
struct RootView: View {
    enum Screen { case splash, home, game }

    @State private var screen: Screen
    @State private var config: GameConfig
    @State private var game: GameViewModel?
    /// Unfinished game on disk (when no game is loaded in memory).
    @State private var saved: SavedGame?
    @State private var stats: PlayerStats
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Settings.migrateCardSizes()
        let (config, autostart) = GameConfig.fromLaunchArguments()
        if UserDefaults.standard.bool(forKey: "resetState") {   // UI tests start clean
            GameStore.clear()
            StatsStore.save(PlayerStats())
        }
        // Scripted launches (UI tests) start from the default settings, so a card size or rule
        // changed by hand in the simulator can't break them. Settings passed as launch
        // arguments still apply (they sit in a domain above the saved ones).
        if autostart || UserDefaults.standard.bool(forKey: "resetState") { Settings.resetToDefaults() }
        _config = State(initialValue: config)
        _screen = State(initialValue: autostart ? .game : .splash)
        _game = State(initialValue: autostart ? GameViewModel(config: config) : nil)
        _saved = State(initialValue: autostart ? nil : GameStore.load())
        _stats = State(initialValue: StatsStore.load())
    }

    /// The game Home offers to resume: the one in memory if unfinished, else the saved one.
    private var resumable: (config: GameConfig, state: GameState)? {
        if let game, !game.state.isFinished { return (game.config, game.state) }
        return saved.map { ($0.config, $0.state) }
    }

    var body: some View {
        ZStack {
            switch screen {
            case .splash:
                SplashView { withAnimation(.easeInOut) { if screen == .splash { screen = .home } } }
                    .transition(.opacity)
            case .home:
                HomeView(config: $config, resumable: resumable, stats: stats,
                         onResume: resume, onStart: { startGame() },
                         onResetStats: { StatsStore.save(PlayerStats()); stats = PlayerStats() })
                    .transition(.opacity)
            case .game:
                if let game {
                    TableView(game: game,
                              onNewGame: { startGame(newSeed: true) },
                              onHome: goHome)
                        .id(ObjectIdentifier(game))
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { game?.save() }
        }
    }

    private func goHome() {
        game?.stop()
        game?.save()
        if game?.state.isFinished == true { game = nil }
        saved = GameStore.load()
        stats = StatsStore.load()
        withAnimation { screen = .home }
    }

    private func resume() {
        if game == nil || game?.state.isFinished == true, let saved {
            game = GameViewModel(saved: saved)
        }
        withAnimation { screen = .game }
    }

    /// Starts a new deal; an unfinished game (in memory or saved) is abandoned and counts as a loss.
    private func startGame(newSeed: Bool = false) {
        if let game, !game.state.isFinished {
            game.abandon()
        } else if let saved, game == nil {
            GameViewModel(saved: saved).abandon()
        }
        game?.stop()
        saved = nil
        if newSeed { config.seed = UInt64.random(in: 0...UInt64.max) }
        config.prefillTurns = 0
        game = GameViewModel(config: config)
        stats = StatsStore.load()
        withAnimation { screen = .game }
    }
}
