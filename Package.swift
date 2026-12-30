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
        .testTarget(
            name: "ImpositionCoreTests",
            dependencies: ["ImpositionCore"],
            path: "Tests/ImpositionCoreTests"
        )
    ]
)
