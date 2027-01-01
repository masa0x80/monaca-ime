import TOMLDecoder

/// 設定ファイルの内容。書かれていない項目は既定値になる。
public struct Configuration: Equatable, Sendable {
    /// 未確定文字がある間だけ止める、macOS のショートカットの番号。Ctrl + Space を割り当てたものだけが対象になる。
    ///
    /// 既定は「前の入力ソースを選択」（60）と「入力メニューの次のソースを選択」（61）。
    public var suspendedShortcuts: [Int32] = [60, 61]
    /// 打鍵がこの時間だけ途切れたら、ライブ変換と予測をする。単位はミリ秒。
    public var conversionDelay = 120
    /// 打鍵がこの時間だけ途切れたら、打ち間違いを調べる。単位はミリ秒。
    public var typoCorrectionDelay = 300

    public init() {}

    public init(toml: String) throws {
        let file = try TOMLDecoder().decode(File.self, from: toml)
        if let shortcuts = file.suspendedShortcuts { suspendedShortcuts = shortcuts }
        if let delay = file.conversionDelay { conversionDelay = max(delay, 0) }
        if let delay = file.typoCorrectionDelay { typoCorrectionDelay = max(delay, 0) }
    }

    private struct File: Decodable {
        var suspendedShortcuts: [Int32]?
        var conversionDelay: Int?
        var typoCorrectionDelay: Int?

        enum CodingKeys: String, CodingKey {
            case suspendedShortcuts = "suspended_shortcuts"
            case conversionDelay = "conversion_delay_ms"
            case typoCorrectionDelay = "typo_correction_delay_ms"
        }
    }
}
