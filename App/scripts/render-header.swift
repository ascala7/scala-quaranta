// Renders the App Store product page header (21:9, 3840 × 1646 PNG): the splash logo and name on
// green felt, with a run and a set from the game's own card art fanned out on either side.
// Built and run by make-header.sh: swiftc -parse-as-library AppIconArt.swift render-header.swift
import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Card art straight from the asset catalog (SVGs already flattened for Apple's renderer).
@MainActor func cardImage(_ name: String) -> NSImage {
    let dir = URL(fileURLWithPath: CommandLine.arguments[2])
    guard let image = NSImage(contentsOf: dir.appendingPathComponent("\(name).imageset/\(name).svg")) else {
        fatalError("no card art for \(name)")
    }
    return image
}

struct Fan: View {
    let cards: [NSImage]
    let width: CGFloat
    /// Spread in degrees between neighbouring cards.
    let spread: Double

    var body: some View {
        ZStack {
            ForEach(Array(cards.enumerated()), id: \.offset) { i, card in
                let mid = Double(cards.count - 1) / 2
                Image(nsImage: card)
                    .resizable()
                    .frame(width: width, height: width * 1.4)
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.05, style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: width * 0.05, y: width * 0.03)
                    .rotationEffect(.degrees((Double(i) - mid) * spread), anchor: .bottom)
                    .offset(x: (CGFloat(i) - CGFloat(mid)) * width * 0.32)
            }
        }
    }
}

struct HeaderArt: View {
    static let size = CGSize(width: 3840, height: 1646)
    let run: [NSImage]
    let set: [NSImage]

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.12, green: 0.52, blue: 0.27), Color(red: 0.02, green: 0.25, blue: 0.11)],
                           center: .center, startRadius: 100, endRadius: 2300)
            // Logo and name in the middle, where every crop keeps them.
            VStack(spacing: 44) {
                Logo()
                    .scaleEffect(3.0)
                    .frame(height: 170 * 3.0)
                Text("Scala Quaranta")
                    .font(.system(size: 210, weight: .heavy, design: .serif))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 8)
                Text("ITALIAN RUMMY")
                    .font(.system(size: 64, weight: .semibold))
                    .tracking(22)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .offset(y: 30)
            // Kept clear of the name, and inside the frame so nothing is cut off at the edges.
            Fan(cards: run, width: 400, spread: 8)
                .rotationEffect(.degrees(-7))
                .offset(x: -1320, y: 90)
            Fan(cards: set, width: 400, spread: 8)
                .rotationEffect(.degrees(7))
                .offset(x: 1390, y: 90)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }
}

@main
struct RenderHeader {
    @MainActor static func main() {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        let view = HeaderArt(run: ["Hearts_7", "Hearts_8", "joker", "Hearts_10"].map(cardImage),
                             set: ["Clubs_King", "Diamonds_King", "Spades_King"].map(cardImage))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = true
        // The renderer gives 16-bit Display P3 with alpha; the store wants a plain 8-bit, opaque
        // sRGB PNG (and a fraction of the file size).
        guard let rendered = renderer.cgImage,
              let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: rendered.width, height: rendered.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { fatalError("render failed") }
        ctx.draw(rendered, in: CGRect(x: 0, y: 0, width: rendered.width, height: rendered.height))
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("render failed") }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { fatalError("write failed") }
        print("header: \(image.width)×\(image.height) → \(out.path)")
    }
}
