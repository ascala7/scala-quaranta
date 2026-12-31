import SwiftUI
import ScalaEngine

/// Home: resume the game in progress, set up a new one, or look at your stats.
struct HomeView: View {
    @Binding var config: GameConfig
    /// The game in progress, if any.
    let resumable: (config: GameConfig, state: GameState)?
    let stats: PlayerStats
    var onResume: () -> Void
    var onStart: () -> Void
    var onResetStats: () -> Void

    @State private var confirmNewGame = false
    @AppStorage(Settings.showTipsKey) private var showTips = true
    @AppStorage(Settings.showTurnSummariesKey) private var showTurnSummaries = true
    @AppStorage(Settings.tableCardSizeKey) private var tableCardSize = Settings.defaultTableCardSize
    @AppStorage(Settings.handCardSizeKey) private var handCardSize = Settings.defaultHandCardSize
    @AppStorage(Settings.noPlayableDiscardsKey) private var noPlayableDiscards = true
    @AppStorage(Settings.closeWithoutDiscardKey) private var closeWithoutDiscard = true
    @AppStorage(Settings.developerModeKey) private var developerMode = false
    @State private var showStats = false
    @State private var showRules = false

    /// "Version 1.0.0 (1)": marketing version and build number, from Info.plist.
    static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(version) (\(build))")
    }

    var body: some View {
        ZStack {
            FeltBackground()
            ScrollView {
                VStack(spacing: 18) {
                    Text(verbatim: "Scala Quaranta")
                        .font(.system(size: 36, weight: .heavy, design: .serif))
                        .foregroundStyle(.white)
                        .padding(.top, 24)

                    if let resumable { resumeCard(resumable.config, resumable.state) }
                    newGameCard
                    statsCard
                    rulesCard
                    settingsCard
                    Text(Self.versionLine)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.55))
                        .accessibilityIdentifier("home.version")
                }
                .padding(24)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
            }
        }
        // An alert, not a confirmation dialog: a dialog dismissed by tapping outside it left the
        // next Deal tap doing nothing (every other tap failed). An alert needs Cancel or New game.
        .alert("Start a new game?", isPresented: $confirmNewGame) {
            Button("New game", role: .destructive) { deal() }
                .accessibilityIdentifier("home.confirmNew")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The game in progress will be counted as a loss.")
        }
        .sheet(isPresented: $showRules) { RulesView() }
        .sheet(isPresented: $showStats) {
            StatsView(stats: stats, onReset: onResetStats)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Cards

    private func resumeCard(_ c: GameConfig, _ state: GameState) -> some View {
        let names = GameViewModel.computerNames(for: c)
        let opponents = (1..<c.playerCount).compactMap { names[$0] }.formatted(.list(type: .and))
        let turn = state.current == 0 ? String(localized: "Your turn")
            : String(localized: "\(names[state.current] ?? String(localized: "Computer"))'s turn")
        let held = state.players[0].hand.count
        let hold = state.players[0].hasOpened ? String(localized: "you hold \(held) cards, opened")
            : String(localized: "you hold \(held) cards")
        return VStack(alignment: .leading, spacing: 10) {
            Label("Game in progress", systemImage: "suit.spade.fill").font(.headline)
            Text("You vs \(opponents) · \(c.difficulty.title)")
                .font(.subheadline)
            Text(verbatim: "\(turn) · \(hold)")
                .font(.footnote).foregroundStyle(.secondary)
            Button(action: onResume) {
                Text("Resume").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.75, green: 0.1, blue: 0.15))
            .accessibilityIdentifier("home.resume")
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var newGameCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New game").font(.title3.weight(.bold))
            section("Players") {
                Picker("Players", selection: $config.playerCount) {
                    ForEach(2...4, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("setup.players")
                Text("You + \(config.playerCount - 1) computers")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            section("Computer difficulty") {
                Picker("Difficulty", selection: $config.difficulty) {
                    ForEach(Difficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("setup.difficulty")
                Text(config.difficulty.blurb)
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if Settings.isDebugBuild && developerMode {
                Toggle("Show AI reasoning", isOn: $config.showReasoning)
                    .font(.subheadline)
            }
            Button {
                if resumable != nil { confirmNewGame = true } else { deal() }
            } label: {
                Text("Deal").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            // Secondary (white outline) when there's a game to resume, which is the main action then.
            .buttonStyle(resumable == nil ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.bordered))
            .tint(resumable == nil ? Color(red: 0.75, green: 0.1, blue: 0.15) : .white)
            .accessibilityIdentifier("setup.start")
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var statsCard: some View {
        Button { showStats = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "chart.bar.fill").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your stats").font(.headline)
                    Text(stats.played == 0 ? String(localized: "No games played yet")
                         : String(localized: "\(stats.played) played · \(stats.wins) won (\(Int((stats.winRate * 100).rounded()))%)"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(18)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.stats")
    }

    private var rulesCard: some View {
        Button { showRules = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "book.fill").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("How to play").font(.headline)
                    Text("The rules of Scala Quaranta").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(18)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.rules")
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Settings").font(.headline)
            Toggle("Show tips", isOn: $showTips)
                .font(.subheadline)
                .accessibilityIdentifier("settings.tips")
            Text("The line under the table telling you what to do next. What's happening (whose turn, your opening points, who won) always shows.")
                .font(.footnote).foregroundStyle(.secondary)
            Toggle("Turn summaries", isOn: $showTurnSummaries)
                .font(.subheadline)
                .accessibilityIdentifier("settings.turnSummaries")
            Text("A line under the table for each computer's turn, e.g. \"Matteo drew and discarded the K♥\".")
                .font(.footnote).foregroundStyle(.secondary)
            Divider().padding(.vertical, 6)
            sizePicker("Table card size", $tableCardSize, id: "settings.tableCardSize")
            sizePicker("Hand card size", $handCardSize, id: "settings.handCardSize")
            Text("Also in the table's ⋯ menu, to adjust while playing. Text follows your iPhone's Text Size setting.")
                .font(.footnote).foregroundStyle(.secondary)
            Divider().padding(.vertical, 6)
            Toggle("No discarding playable cards", isOn: $noPlayableDiscards)
                .font(.subheadline)
                .accessibilityIdentifier("settings.noPlayableDiscards")
            Text(noPlayableDiscards
                 ? String(localized: "House rule: you can't discard a card that fits a set or run on the table, even after opening — except your last card, to win.")
                 : String(localized: "Base rules: only players who haven't opened are barred from discarding a card that fits a set or run on the table."))
                .font(.footnote).foregroundStyle(.secondary)
            Toggle("Close without discarding", isOn: $closeWithoutDiscard)
                .font(.subheadline)
                .padding(.top, 6)
                .accessibilityIdentifier("settings.closeWithoutDiscard")
            Text(closeWithoutDiscard
                 ? String(localized: "You can win by laying down or adding your last card to a set or run: no discard needed.")
                 : String(localized: "You always keep a card to discard: discarding your last card is how you close."))
                .font(.footnote).foregroundStyle(.secondary)
            Text("Applies to new games.")
                .font(.footnote).foregroundStyle(.secondary)
            if Settings.isDebugBuild {
                Divider().padding(.vertical, 6)
                Toggle("Developer options", isOn: $developerMode)
                    .font(.subheadline)
                    .accessibilityIdentifier("settings.developer")
                Text("Debug builds only: the AI reasoning toggle, ticker and log.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onChange(of: developerMode) { _, on in if !on { config.showReasoning = false } }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func sizePicker(_ title: LocalizedStringKey, _ size: Binding<CardSize>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline)
            Picker(title, selection: size) {
                ForEach(CardSize.allCases) { Text($0.short).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(id)
        }
        .padding(.vertical, 2)
    }

    private func deal() {
        config.seed = UInt64.random(in: 0...UInt64.max)
        onStart()
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
    }
}

/// Type-erased primitive button style, so a button can switch style with state.
private struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

/// Your record across all games.
struct StatsView: View {
    let stats: PlayerStats
    var onReset: () -> Void
    @State private var confirmReset = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Games") {
                    row("Played", stats.played, id: "played")
                    row("Won", stats.wins, id: "wins")
                    LabeledContent("Win rate", value: stats.played == 0 ? "–" : "\(Int((stats.winRate * 100).rounded()))%")
                }
                Section {
                    row("Openings", stats.openings, id: "openings")
                    row("Sets & runs laid", stats.melds, id: "melds")
                    row("Jokers used", stats.jokers, id: "jokers")
                } header: {
                    Text("Your play")
                } footer: {
                    Text("Openings: games in which you laid your first 40 points. Jokers used: jokers you put on the table.")
                }
                Section("By difficulty") {
                    ForEach(Difficulty.allCases, id: \.self) { d in
                        let r = stats.byDifficulty[d.rawValue] ?? .init()
                        LabeledContent(d.title, value: r.played == 0 ? "–" : String(localized: "\(r.wins) of \(r.played) won"))
                    }
                }
                Section {
                    Button("Reset stats", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Unfinished games you leave for a new one count as losses.")
                }
            }
            .navigationTitle("Your stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("Reset all stats?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { onReset(); dismiss() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: Int, id: String) -> some View {
        LabeledContent(title, value: "\(value)")
            .accessibilityIdentifier("stats.\(id)")
    }
}
