// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TripNative",
    platforms: [.macOS(.v12)],
    products: [.library(name: "TripNative", type: .dynamic, targets: ["TripNative"])],
    dependencies: [.package(name: "LocomoSwift", path: "../../..")],
    targets: [
        .target(name: "CJNI"),
        .target(name: "TripNative", dependencies: [
            "CJNI", .product(name: "LocomoSwiftGTFS", package: "LocomoSwift"),
        ], linkerSettings: [
            // Foundation needs OpenSSL, for its networking part.
            .linkedLibrary("ssl"), .linkedLibrary("crypto"),
            // Report a missing symbol now, rather than when the app starts.
            .unsafeFlags(["-Xlinker", "--no-undefined"]),
        ]),
    ]
)
