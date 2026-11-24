// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LingoBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CoreKit", targets: ["CoreKit"]),
        .library(name: "TranslationKit", targets: ["TranslationKit"]),
        .executable(name: "LingoBar", targets: ["LingoBarApp"])
    ],
    targets: [
        .target(
            name: "CoreKit",
            path: "Sources/CoreKit",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .target(
            name: "TranslationKit",
            dependencies: ["CoreKit"],
            path: "Sources/TranslationKit"
        ),
        .executableTarget(
            name: "LingoBarApp",
            dependencies: ["CoreKit"],
            path: "Sources/LingoBarApp"
        ),
        .testTarget(
            name: "CoreKitTests",
            dependencies: ["CoreKit", "LingoBarApp"],
            path: "Tests/CoreKitTests"
        ),
        .testTarget(
            name: "TranslationKitTests",
            dependencies: ["TranslationKit", "CoreKit"],
            path: "Tests/TranslationKitTests"
        )
    ],
    swiftLanguageModes: [.v6]
)
