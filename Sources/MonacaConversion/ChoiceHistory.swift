import Foundation

/// 読みごとに、最後に選んだ候補を覚える。
///
/// エンジンの学習だけでは、zenz の判断が勝って選んだ候補が先頭に来ないことがあるため、別に持つ。
struct ChoiceHistory {
    private struct Entry: Codable {
        var text: String
        var lastUsed: Date
    }

    static let limit = 10_000

    private let fileURL: URL
    private var entries: [String: Entry]

    /// ファイルがないか読めなければ、空から始める。
    init(directoryURL: URL) {
        fileURL = directoryURL.appending(path: "choices.json")
        let data = try? Data(contentsOf: fileURL)
        entries = data.flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    subscript(reading: String) -> String? { entries[reading]?.text }

    /// 読みがこの文字列で始まる候補を、最近選んだ順に返す。
    func entries(withPrefix prefix: String) -> [(reading: String, text: String)] {
        entries.filter { $0.key.hasPrefix(prefix) && $0.key != prefix }
            .sorted { $0.value.lastUsed > $1.value.lastUsed }
            .map { ($0.key, $0.value.text) }
    }

    mutating func record(_ text: String, for reading: String) {
        entries[reading] = Entry(text: text, lastUsed: Date())
        if entries.count > Self.limit {
            // 毎回並べ替えずに済むよう、古いものから 1 割をまとめて捨てる。
            let oldest = entries.sorted { $0.value.lastUsed < $1.value.lastUsed }
            for (reading, _) in oldest.prefix(Self.limit / 10) { entries[reading] = nil }
        }
        // 保存に失敗しても入力は続けられる。次に選んだときにまた保存する。
        try? JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
    }

    mutating func removeAll() {
        entries = [:]
        try? FileManager.default.removeItem(at: fileURL)
    }
}
