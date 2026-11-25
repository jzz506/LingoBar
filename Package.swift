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
        .library(name: "OCRKit", targets: ["OCRKit"]),
        .executable(name: "LingoBar", targets: ["LingoBarApp"]),
        .executable(name: "lingobar-perf", targets: ["PerformanceProbe"])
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
            dependencies: ["CoreKit", "OCRKit", "TranslationKit"],
            path: "Sources/LingoBarApp"
        ),
        .executableTarget(
            name: "PerformanceProbe",
            dependencies: ["CoreKit", "OCRKit", "TranslationKit"],
            path: "Sources/PerformanceProbe"
        ),
        .testTarget(
            name: "CoreKitTests",
            dependencies: ["CoreKit", "LingoBarApp", "OCRKit"],
            path: "Tests/CoreKitTests"
        ),
        .testTarget(
            name: "TranslationKitTests",
            dependencies: ["TranslationKit", "CoreKit"],
            path: "Tests/TranslationKitTests"
        ),
        .target(
            name: "OCRKit",
            dependencies: ["CoreKit"],
            path: "Sources/OCRKit"
        ),
        .testTarget(
            name: "OCRKitTests",
            dependencies: ["OCRKit", "CoreKit"],
            path: "Tests/OCRKitTests"
        ),
        .testTarget(
            name: "AcceptanceTests",
            dependencies: ["CoreKit", "TranslationKit", "OCRKit", "LingoBarApp"],
            path: "Tests/AcceptanceTests"
        )
    ],
    swiftLanguageModes: [.v6]
)
