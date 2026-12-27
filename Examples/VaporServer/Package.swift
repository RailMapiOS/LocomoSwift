// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DepartureServer",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(name: "LocomoSwift", path: "../.."),
        .package(url: "https://github.com/vapor/vapor.git", from: "4.122.0"),
    ],
    targets: [
        .executableTarget(name: "App", dependencies: [
            .product(name: "LocomoSwift", package: "LocomoSwift"),
            .product(name: "Vapor", package: "vapor"),
        ]),
        .testTarget(name: "AppTests", dependencies: [
            "App", .product(name: "VaporTesting", package: "vapor"),
        ]),
    ]
)
