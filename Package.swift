// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AppTool",
    platforms: [
        .iOS(.v15),
        // macOS 只为「本机跑单测」而加：UI 相关的代码全部用 canImport(UIKit) 隔开
        .macOS(.v12),
    ],
    products: [
        .library(name: "AppTool", targets: ["AppTool"]),
    ],
    targets: [
        .target(name: "AppTool"),
        .testTarget(name: "AppToolTests", dependencies: ["AppTool"]),
    ]
)
