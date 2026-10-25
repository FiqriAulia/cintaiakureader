// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CintaiAkuReader",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "CintaiAkuReader", targets: ["CintaiAkuReader"]),
        .library(name: "CintaiAkuReaderPlayer", targets: ["CintaiAkuReaderPlayer"]),
        .executable(name: "cintaiakureader-cli", targets: ["cintaiakureader-cli"]),
        .executable(name: "cintaiakureader-player", targets: ["cintaiakureader-player"]),
        .executable(name: "cintaiakureader-player-s", targets: ["cintaiakureader-player-s"]),
    ],
    targets: [
        .target(name: "CintaiAkuReader"),
        // Inti player: SwiftUI + ImageIO + AVFoundation saja (tanpa AppKit), supaya bisa dipindah ke iPad.
        .target(name: "CintaiAkuReaderPlayer", dependencies: ["CintaiAkuReader"]),
        .executableTarget(name: "cintaiakureader-cli", dependencies: ["CintaiAkuReader"]),
        .executableTarget(name: "cintaiakureader-player", dependencies: ["CintaiAkuReaderPlayer"]),
        // Aplikasi macOS terpisah untuk Majikoi S (nama, ikon, bundle id, folder pilihan, dan folder data sendiri).
        .executableTarget(name: "cintaiakureader-player-s", dependencies: ["CintaiAkuReaderPlayer"]),
        .testTarget(name: "CintaiAkuReaderTests", dependencies: ["CintaiAkuReader"]),
        .testTarget(name: "CintaiAkuReaderPlayerTests", dependencies: ["CintaiAkuReaderPlayer", "CintaiAkuReader"]),
    ]
)
