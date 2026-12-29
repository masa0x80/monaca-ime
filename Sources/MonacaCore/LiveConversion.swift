/// 入力中の読みを変換した結果。
struct LiveConversion {
    /// 1 文字だけでは「か」が「蚊」になるなど、目障りな変換が多い。
    private static let minimumReadingCount = 2

    /// 読みの先頭 readingCount 文字を変換した結果。短い順に並ぶ。
    /// 打った文字を消したときに、変換し直さずに前の表示へ戻せるよう、途中の結果も残す。
    private var results: [(readingCount: Int, text: String)] = []
    /// 読みに戻す操作をしたあとは、確定するか取り消すまで変換も訂正もしない。
    private(set) var isSuspended = false

    var isShown: Bool { !results.isEmpty }

    func needsUpdate(for reading: String) -> Bool {
        let count = reading.count
        return !isSuspended && count >= Self.minimumReadingCount
            && results.last?.readingCount != count
    }

    /// 変換済みの部分だけを置き換える。続きはかなのまま残る。
    func apply(to text: String) -> String {
        guard let last = results.last else { return text }
        return last.text + text.dropFirst(last.readingCount)
    }

    mutating func record(_ text: String, readingCount: Int) {
        results.append((readingCount, text))
    }

    mutating func truncate(to count: Int) {
        while let last = results.last, last.readingCount > count { results.removeLast() }
    }

    mutating func suspend() {
        results = []
        isSuspended = true
    }
}
