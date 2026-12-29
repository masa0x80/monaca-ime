// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "monaca-ime",
    platforms: [.macOS(.v26)],
    targets: [
        // 入力ロジック。AppKit にも変換エンジンにも依存させず、単体でテストできるようにする。
        .target(name: "MonacaCore"),
        .testTarget(name: "MonacaCoreTests", dependencies: ["MonacaCore"]),
    ]
)
