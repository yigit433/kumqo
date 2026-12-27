// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Kumqo",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "KumqoCore", targets: ["KumqoCore"]),
        .executable(name: "Kumqo", targets: ["KumqoApp"]),
        .executable(name: "kumqo-cli", targets: ["KumqoCLI"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0")
    ],
    targets: [
        .target(name: "KumqoCore", resources: [.copy("Resources")]),
        // The frozen XPC wire protocol stays at its sealed source path. It is compiled
        // into the renamed module without changing its Objective-C identity.
        .target(name: "KumqoUpdates", dependencies: [.product(name: "Sparkle", package: "Sparkle")], path: "Sources", exclude: ["KumqoApp", "KumqoCore", "KumqoCLI", "UpdateCredentialBroker"], sources: ["KumqoUpdates", "TangerineUpdates/UpdateCredentialBrokerProtocol.swift"]),
        .executableTarget(name: "KumqoApp", dependencies: ["KumqoCore", "KumqoUpdates"], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(name: "KumqoCLI", dependencies: ["KumqoCore"]),
        .testTarget(name: "KumqoCoreTests", dependencies: ["KumqoCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "KumqoUpdatesTests", dependencies: ["KumqoUpdates"])
    ],
    swiftLanguageModes: [.v5]
)
