import TOMLDecoder

/// 設定ファイルの内容。書かれていない項目は既定値になる。
public struct Configuration: Equatable, Sendable {
    /// 未確定文字がある間だけ止める、macOS のショートカットの番号。Ctrl + Space を割り当てたものだけが対象になる。
    ///
    /// 既定は「前の入力ソースを選択」（60）と「入力メニューの次のソースを選択」（61）。
    public var suspendedShortcuts: [Int32] = [60, 61]

    public init() {}

    public init(toml: String) throws {
        let file = try TOMLDecoder().decode(File.self, from: toml)
        if let shortcuts = file.suspendedShortcuts { suspendedShortcuts = shortcuts }
    }

    private struct File: Decodable {
        var suspendedShortcuts: [Int32]?

        enum CodingKeys: String, CodingKey {
            case suspendedShortcuts = "suspended_shortcuts"
        }
    }
}
