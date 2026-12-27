// swift-tools-version: 6.0
import PackageDescription

// Everything BARBELL knows that is not a screen: models, the training engine, the plan generator,
// insights, storage and the coach. No UIKit or SwiftUI, so `swift test` runs it on a Mac in seconds.
let package = Package(
    name: "BarbellCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "BarbellCore", targets: ["BarbellCore"])],
    targets: [
        .target(name: "BarbellCore", resources: [.process("Resources")]),
        .testTarget(name: "BarbellCoreTests", dependencies: ["BarbellCore"], resources: [.copy("Fixtures")]),
    ]
)
