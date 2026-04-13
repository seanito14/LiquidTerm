// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "LiquidTerm",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
    ],
    products: [
        .library(name: "LiquidTermCore", targets: ["LiquidTermCore"]),
        .library(name: "LiquidTermUI", targets: ["LiquidTermUI"]),
        .executable(name: "LiquidTermMac", targets: ["LiquidTermMac"]),
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", from: "1.2.0"),
        .package(url: "https://github.com/orlandos-nl/Citadel.git", from: "0.12.0"),
    ],
    targets: [
        // Shared core — transport, settings, session management. No UI imports.
        .target(
            name: "LiquidTermCore",
            dependencies: [
                .product(name: "Citadel", package: "Citadel"),
            ],
            path: "Sources/LiquidTermCore",
            resources: [
                .process("Resources"),
            ]
        ),

        // Shared SwiftUI views — terminal wrapper, connection sheet, settings.
        .target(
            name: "LiquidTermUI",
            dependencies: [
                "LiquidTermCore",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            path: "Sources/LiquidTermUI"
        ),

        // macOS executable — Liquid Glass chrome, AppKit lifecycle.
        .executableTarget(
            name: "LiquidTermMac",
            dependencies: [
                "LiquidTermCore",
                "LiquidTermUI",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            path: "Sources/LiquidTermMac"
        ),

        // iOS/iPadOS — built via Xcode, not `swift build`.
        // Listed as a library so SPM resolves it; Xcode project adds the app wrapper.
        .target(
            name: "LiquidTermMobile",
            dependencies: [
                "LiquidTermCore",
                "LiquidTermUI",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ],
            path: "Sources/LiquidTermMobile"
        ),

        // Tests
        .testTarget(
            name: "LiquidTermCoreTests",
            dependencies: ["LiquidTermCore"],
            path: "Tests/LiquidTermCoreTests"
        ),
    ]
)
