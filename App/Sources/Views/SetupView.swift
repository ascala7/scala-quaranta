import SwiftUI
import ScalaEngine

/// Choose the number of players (you + computers) and the computers' difficulty.
struct SetupView: View {
    @Binding var config: GameConfig
    var onStart: () -> Void

    var body: some View {
        ZStack {
            FeltBackground()
            VStack(spacing: 22) {
                Text("New Game")
                    .font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 18) {
                    section("Players") {
                        Picker("Players", selection: $config.playerCount) {
                            ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("setup.players")
                        Text("You + \(config.playerCount - 1) computer\(config.playerCount == 2 ? "" : "s")")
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

                    Toggle("Show AI reasoning", isOn: $config.showReasoning)
                        .font(.subheadline)
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Button {
                    config.seed = UInt64.random(in: 0...UInt64.max)
                    onStart()
                } label: {
                    Text("Deal")
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.75, green: 0.1, blue: 0.15))
                .accessibilityIdentifier("setup.start")
            }
            .padding(24)
            .frame(maxWidth: 440)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
    }
}
