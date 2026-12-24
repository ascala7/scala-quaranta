import SwiftUI

// Pure SwiftUI with no app dependencies: App/scripts/make-app-icon.sh compiles this file on macOS
// to render the app icon, so keep it free of UIKit and of the app's other types.

/// Three fanned cards showing the suits, with "40" on the front card. Shared by the splash
/// screen and the app icon.
struct Logo: View {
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

/// The app icon: the splash logo and name on green felt, 1024 × 1024 (iOS rounds the corners).
struct AppIconArt: View {
    static let size: CGFloat = 1024

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.12, green: 0.52, blue: 0.27), Color(red: 0.02, green: 0.25, blue: 0.11)],
                           center: .center, startRadius: 60, endRadius: 760)
            VStack(spacing: 30) {
                Logo()
                    .scaleEffect(2.6)
                    .frame(height: 170 * 2.6)
                // Two lines: "Scala Quaranta" on one line would be too small to read on a phone.
                VStack(spacing: -24) {
                    Text(verbatim: "Scala")
                    Text(verbatim: "Quaranta")
                }
                .font(.system(size: 170, weight: .heavy, design: .serif))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
            }
            .offset(y: 10)
        }
        .frame(width: Self.size, height: Self.size)
    }
}
