import SwiftUI

@main
struct ScalaQuarantaApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

/// Splash → setup → table.
struct RootView: View {
    enum Screen { case splash, setup, game }

    @State private var screen: Screen
    @State private var config: GameConfig
    @State private var game: GameViewModel?

    init() {
        let (config, autostart) = GameConfig.fromLaunchArguments()
        _config = State(initialValue: config)
        _screen = State(initialValue: autostart ? .game : .splash)
        _game = State(initialValue: autostart ? GameViewModel(config: config) : nil)
    }

    var body: some View {
        ZStack {
            switch screen {
            case .splash:
                SplashView { withAnimation(.easeInOut) { if screen == .splash { screen = .setup } } }
                    .transition(.opacity)
            case .setup:
                SetupView(config: $config) { startGame() }
                    .transition(.opacity)
            case .game:
                if let game {
                    TableView(game: game,
                              onNewGame: { startGame(newSeed: true) },
                              onSetup: { game.stop(); withAnimation { screen = .setup } })
                        .id(ObjectIdentifier(game))
                        .transition(.opacity)
                }
            }
        }
    }

    private func startGame(newSeed: Bool = false) {
        game?.stop()
        if newSeed { config.seed = UInt64.random(in: 0...UInt64.max) }
        config.prefillTurns = 0
        game = GameViewModel(config: config)
        withAnimation { screen = .game }
    }
}
