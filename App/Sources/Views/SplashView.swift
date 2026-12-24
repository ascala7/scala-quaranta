import SwiftUI

/// Welcome screen with a generic logo; advances on tap or after a moment.
struct SplashView: View {
    var onContinue: () -> Void
    @State private var appeared = false

    var body: some View {
        ZStack {
            FeltBackground()
            VStack(spacing: 28) {
                Logo()
                    .scaleEffect(appeared ? 1 : 0.8)
                    .opacity(appeared ? 1 : 0)
                VStack(spacing: 6) {
                    Text(verbatim: "Scala Quaranta")
                        .font(.system(size: 46, weight: .heavy, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("ITALIAN RUMMY")
                        .font(.footnote.weight(.semibold))
                        .tracking(4)
                        .opacity(0.7)
                }
                .foregroundStyle(.white)
                .opacity(appeared ? 1 : 0)
            }
            VStack {
                Spacer()
                Text("Tap to play")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.bottom, 40)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onContinue)
        .accessibilityIdentifier("splash")
        .task {
            withAnimation(.spring(duration: 0.8)) { appeared = true }
            try? await Task.sleep(for: .seconds(2.2))
            onContinue()
        }
    }
}
