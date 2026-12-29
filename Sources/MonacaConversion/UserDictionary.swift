public import Foundation

/// 「読み、タブ、単語」を 1 行ずつ書いたテキストファイルの辞書。
///
/// 3 列目以降は無視するので、Google 日本語入力や Mozc から書き出したファイルも使える。
public struct UserDictionary {
    struct Entry: Equatable {
        /// ひらがなに揃えた読み。
        var reading: String
        var word: String
    }

    /// 新しく作るファイルに書いておく説明。
    public static let template = """
        # Monaca のユーザー辞書
        # 「読み」と「単語」をタブで区切り、1 行に 1 語ずつ書く。保存すると、次の変換から使われる。
        # 「#」で始まる行は無視する。
        #
        # もなか\tMonaca

        """

    private struct Stamp: Equatable {
        var modified: Date?
        var size: Int?
        var file: Int?
    }

    private let fileURL: URL
    private var stamp: Stamp?
    private(set) var entries: [Entry] = []

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// 前回から変わっていれば読み直す。
    /// - Returns: 読み直したら true。
    mutating func reloadIfChanged() -> Bool {
        // dotfiles などへのシンボリックリンクでも、リンク先の変更に気づけるようにする。
        let url = fileURL.resolvingSymlinksInPath()
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let current = Stamp(
            modified: attributes?[.modificationDate] as? Date,
            size: attributes?[.size] as? Int,
            file: attributes?[.systemFileNumber] as? Int)
        guard current != stamp else { return false }
        stamp = current
        let data = (try? Data(contentsOf: url)) ?? Data()
        entries = Self.parse(String(decoding: data, as: UTF8.self))
        return true
    }

    /// 読みが完全に一致する単語を、ファイルに書かれた順に返す。
    func words(for reading: String) -> [String] {
        entries.filter { $0.reading == reading }.map(\.word)
    }

    static func parse(_ text: String) -> [Entry] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            guard !line.hasPrefix("#") else { return nil }
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard columns.count >= 2, !columns[0].isEmpty, !columns[1].isEmpty else { return nil }
            let reading =
                columns[0].applyingTransform(.hiraganaToKatakana, reverse: true) ?? columns[0]
            return Entry(reading: reading, word: columns[1])
        }
    }
}
