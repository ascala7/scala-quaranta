// Renders AppIconArt (Sources/Views/AppIconArt.swift) to a 1024 px opaque PNG.
// Built and run by make-app-icon.sh: swiftc -parse-as-library AppIconArt.swift render-icon.swift
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

@main
struct RenderIcon {
    @MainActor static func main() {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        let renderer = ImageRenderer(content: AppIconArt())
        renderer.scale = 1
        renderer.isOpaque = true   // App Store icons can't have an alpha channel
        guard let image = renderer.cgImage,
              let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("render failed") }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { fatalError("write failed") }
        print("icon: \(image.width)×\(image.height) → \(out.path)")
    }
}
