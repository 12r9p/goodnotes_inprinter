// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GoodNotesInprinter",
    defaultLocalization: "ja",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "GoodNotesInprinter", targets: ["GoodNotesInprinter"]),
        .executable(name: "GoodNotesInprinterShare", targets: ["GoodNotesInprinterShare"]),
        .library(name: "ImpositionCore", targets: ["ImpositionCore"])
    ],
    targets: [
        .target(
            name: "ImpositionCore",
            path: "Sources/ImpositionCore"
        ),
        .executableTarget(
            name: "GoodNotesInprinter",
            dependencies: ["ImpositionCore"],
            path: "Sources/GoodNotesInprinter"
        ),
        .executableTarget(
            name: "GoodNotesInprinterShare",
            dependencies: ["ImpositionCore"],
            path: "Sources/GoodNotesInprinterShare",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library", "-application-extension"])
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain", "-Xlinker", "-application_extension"])
            ]
        ),
        .testTarget(
            name: "ImpositionCoreTests",
            dependencies: ["ImpositionCore"],
            path: "Tests/ImpositionCoreTests"
        )
    ]
)
