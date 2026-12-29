// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "monaca-ime",
    platforms: [.macOS(.v26)],
    dependencies: [
        // 1.0 までは互換性が崩れることがあるため、バージョンを固定する。
        .package(url: "https://github.com/azooKey/AzooKeyKanaKanjiConverter", exact: "0.11.2")
    ],
    targets: [
        // 入力ロジック。AppKit にも変換エンジンにも依存させず、単体でテストできるようにする。
        .target(name: "MonacaCore"),
        // 変換エンジンとの接続。エンジンを差し替えるときはここだけを変える。
        .target(
            name: "MonacaConversion",
            dependencies: [
                "MonacaCore",
                .product(name: "KanaKanjiConverterModule", package: "AzooKeyKanaKanjiConverter"),
            ]
        ),
        // InputMethodKit との接続。IMK のヘッダーには並行性の注釈がないため Swift 5 モードにする。
        .executableTarget(
            name: "MonacaIME",
            dependencies: ["MonacaCore", "MonacaConversion"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("InputMethodKit"),
            ]
        ),
        .testTarget(name: "MonacaCoreTests", dependencies: ["MonacaCore"]),
        .testTarget(name: "MonacaConversionTests", dependencies: ["MonacaConversion"]),
    ]
)
