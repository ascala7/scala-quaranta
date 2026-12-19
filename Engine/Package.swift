// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScalaEngine",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "ScalaEngine", targets: ["ScalaEngine"]),
    ],
    targets: [
        .target(name: "ScalaEngine"),
        .testTarget(name: "ScalaEngineTests", dependencies: ["ScalaEngine"]),
    ]
)
