// swift-tools-version: 5.9
// 只在 Linux 上检查 Core 目录：真编译，并跑测试。应用本身用 iDUT.xcodeproj。
import PackageDescription

let package = Package(
    name: "CoreCheck",
    targets: [
        .target(name: "CryptoKit", path: "Sources/CryptoKit"),
        .target(name: "Core", dependencies: ["CryptoKit"], path: "Sources/Core"),
        .testTarget(name: "CoreTests", dependencies: ["Core"], path: "Tests/CoreTests")
    ]
)
