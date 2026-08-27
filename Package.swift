// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Vintide",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Vintide", targets: ["Vintide"])
    ],
    targets: [
        .executableTarget(
            name: "Vintide",
            path: "Sources/Vintide"
        ),
        .testTarget(
            name: "VintideTests",
            dependencies: ["Vintide"]
        )
    ]
)
