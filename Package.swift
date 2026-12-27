// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "LocomoSwift",
    platforms: [
        .macOS(.v12),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8)
    ],
    products: [
        /// All-in-one: GTFS Static + Realtime
        .library(name: "LocomoSwift", targets: ["LocomoSwift"]),
        /// GTFS Static only (Feed, Agency, Route, Stop, Trip, StopTime, CalendarDate, DataSource)
        .library(name: "LocomoSwiftGTFS", targets: ["LocomoSwiftGTFS"]),
        /// GTFS Realtime only (RealtimeManager, protobuf, mappers)
        .library(name: "LocomoSwiftRT", targets: ["LocomoSwiftRT"]),
        /// MapKit types for GTFS Static data (empty on Linux and Android, and not part of LocomoSwift)
        .library(name: "LocomoSwiftMapKit", targets: ["LocomoSwiftMapKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", .upToNextMinor(from: "0.9.21")),
        .package(url: "https://github.com/apple/swift-protobuf.git", .upToNextMinor(from: "1.30.0"))
    ],
    targets: [
        // MARK: - GTFS Static
        .target(
            name: "LocomoSwiftGTFS",
            dependencies: [
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ]
        ),

        // MARK: - GTFS Realtime
        .target(
            name: "LocomoSwiftRT",
            dependencies: [
                "LocomoSwiftGTFS",
                .product(name: "SwiftProtobuf", package: "swift-protobuf")
            ]
        ),

        // MARK: - Umbrella (re-exports GTFS + RT)
        .target(
            name: "LocomoSwift",
            dependencies: ["LocomoSwiftGTFS", "LocomoSwiftRT"]
        ),

        // MARK: - MapKit
        .target(
            name: "LocomoSwiftMapKit",
            dependencies: ["LocomoSwiftGTFS"]
        ),

        // MARK: - Tests
        .testTarget(
            name: "LocomoSwiftTests",
            dependencies: [
                "LocomoSwift", "LocomoSwiftGTFS", "LocomoSwiftRT", "LocomoSwiftMapKit",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            resources: [
                .copy("Resources/export_gtfs_voyages.zip"),
                .copy("Resources/MiniGTFS"),
                .copy("Resources/MiniGTFS.zip")
            ]
        ),
    ]
)
