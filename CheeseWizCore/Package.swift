// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "CheeseWizCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CheeseWizCore", targets: ["CheeseWizCore"])
    ],
    targets: [
        .target(
            name: "CheeseWizCore",
            resources: [.process("Resources")],
            swiftSettings: strict
        ),
        .testTarget(
            name: "CheeseWizCoreTests",
            dependencies: ["CheeseWizCore"],
            swiftSettings: strict
        ),
    ]
)
