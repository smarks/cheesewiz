// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DrawIcon",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "../../CheeseWizCore")],
    targets: [
        .executableTarget(
            name: "DrawIcon",
            dependencies: ["CheeseWizCore"],
            path: ".",
            sources: ["DrawIcon.swift"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        )
    ]
)
