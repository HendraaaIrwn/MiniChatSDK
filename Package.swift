// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MiniChatSDK",
    platforms: [.iOS(.v12)],
    products: [
        .library(name: "MiniChatSDK", targets: ["MiniChatSDK"])
    ],
    targets: [
        .target(name: "MiniChatSDK"),
        .testTarget(name: "MiniChatSDKTests", dependencies: ["MiniChatSDK"])
    ],
    swiftLanguageVersions: [.v5]
)
