// swift-tools-version: 6.2.3
import PackageDescription

let package = Package(
    name: "TransitMCP",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "LocomoSwift", path: "../.."),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "1.0.0"),
    ],
    targets: [
        .executableTarget(name: "TransitMCP", dependencies: [
            .product(name: "LocomoSwift", package: "LocomoSwift"),
            .product(name: "MCP", package: "swift-sdk"),
        ]),
        .testTarget(name: "TransitMCPTests", dependencies: [
            "TransitMCP",
            .product(name: "LocomoSwift", package: "LocomoSwift"),
            .product(name: "MCP", package: "swift-sdk"),
        ]),
    ]
)
