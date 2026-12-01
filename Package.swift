// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MiniChatSDK",
    platforms: [.iOS(.v12)],
    products: [
        .library(name: "MiniChatSDK", targets: ["MiniChatSDK"])
    ],
    dependencies: [
        .package(url: "https://github.com/daltoniam/Starscream.git", exact: "4.0.8")
    ],
    targets: [
        .target(name: "MiniChatSDK", dependencies: ["Starscream"]),
        .testTarget(name: "MiniChatSDKTests", dependencies: ["MiniChatSDK"])
    ],
    swiftLanguageVersions: [.v5]
)
