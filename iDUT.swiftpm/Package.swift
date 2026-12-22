// swift-tools-version: 5.9

// i大工 液态玻璃版。用 iPad 或 Mac 上的 Swift Playground 打开这个工程就能运行。
// 登录与数据接口的逻辑移植自 https://github.com/zhchmmx/my-dut ，遵循 GPL-3.0。

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "i大工",
    platforms: [
        .iOS("26.0")
    ],
    products: [
        .iOSApplication(
            name: "i大工",
            targets: ["AppModule"],
            bundleIdentifier: "local.idut.liquid",
            displayVersion: "0.2",
            bundleVersion: "2",
            appIcon: .asset("AppIcon"),
            accentColor: .asset("AccentColor"),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .outgoingNetworkConnections(),
                .appTransportSecurity(configuration: .init(
                    allowsArbitraryLoadsInWebContent: true,
                    exceptionDomains: [
                        .init(
                            domainName: "dlut.edu.cn",
                            includesSubdomains: true,
                            exceptionAllowsInsecureHTTPLoads: true
                        )
                    ]
                ))
            ],
            appCategory: .education
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
