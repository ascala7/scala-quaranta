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
                    Text("Scala 40")
                        .font(.system(size: 46, weight: .heavy, design: .serif))
                    Text("SCALA QUARANTA")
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

/// Three fanned cards showing the suits, with "40" on the front card.
private struct Logo: View {
    var body: some View {
        ZStack {
            ForEach(Array(["suit.club.fill", "suit.heart.fill", "suit.spade.fill"].enumerated()), id: \.offset) { i, symbol in
                let angle = Double(i - 1) * 14
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white)
                    .frame(width: 96, height: 136)
                    .overlay {
                        if i == 2 {
                            Text("40")
                                .font(.system(size: 44, weight: .black, design: .serif))
                                .foregroundStyle(Color(red: 0.75, green: 0.1, blue: 0.15))
                        } else {
                            Image(systemName: symbol)
                                .font(.system(size: 26))
                                .foregroundStyle(i == 1 ? Color(red: 0.75, green: 0.1, blue: 0.15) : .black)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .padding(10)
                        }
                    }
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                    .rotationEffect(.degrees(angle), anchor: .bottom)
                    .offset(x: CGFloat(i - 1) * 26)
            }
        }
        .frame(height: 170)
    }
}
