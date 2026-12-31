// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "monaca-ime",
    platforms: [.macOS(.v26)],
    dependencies: [
        // 1.0 までは互換性が崩れることがあるため、バージョンを固定する。
        .package(url: "https://github.com/azooKey/AzooKeyKanaKanjiConverter", exact: "0.11.2", traits: ["Zenzai"]),
        .package(url: "https://github.com/dduan/TOMLDecoder", exact: "0.4.5"),
    ],
    targets: [
        // 入力ロジック。AppKit にも変換エンジンにも依存させず、単体でテストできるようにする。
        .target(
            name: "MonacaCore",
            dependencies: [.product(name: "TOMLDecoder", package: "TOMLDecoder")]
        ),
        // 変換エンジンとの接続。エンジンを差し替えるときはここだけを変える。
        .target(
            name: "MonacaConversion",
            dependencies: [
                "MonacaCore",
                .product(name: "KanaKanjiConverterModule", package: "AzooKeyKanaKanjiConverter"),
            ],
            // Zenzai を有効にしたエンジンは C++ 相互運用でビルドされるため、利用側も揃える。
            swiftSettings: [.interoperabilityMode(.Cxx)]
        ),
        // InputMethodKit との接続。IMK のヘッダーには並行性の注釈がないため Swift 5 モードにする。
        .executableTarget(
            name: "MonacaIME",
            dependencies: ["MonacaCore", "MonacaConversion"],
            swiftSettings: [.swiftLanguageMode(.v5), .interoperabilityMode(.Cxx)],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("InputMethodKit"),
                // アプリに同梱した llama.framework を読み込む。
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(name: "MonacaCoreTests", dependencies: ["MonacaCore"]),
        .testTarget(
            name: "MonacaConversionTests",
            dependencies: ["MonacaConversion"],
            swiftSettings: [.interoperabilityMode(.Cxx)]
        ),
    ]
)
