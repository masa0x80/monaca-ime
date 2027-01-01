/// 入力中の読みを変換した結果。
struct LiveConversion {
    /// 1 文字だけでは「か」が「蚊」になるなど、目障りな変換が多い。
    private static let minimumReadingCount = 2

    /// 読みの先頭 readingCount 文字を変換した結果。短い順に並ぶ。
    /// 打った文字を消したときに、変換し直さずに前の表示へ戻せるよう、途中の結果も残す。
    private var results: [Result] = []
    private struct Result {
        var readingCount: Int
        var text: String
        /// 実際に変換した読み。打ち間違いを直していれば、打った読みとは違う。
        var convertedReading: String
        /// 打ち間違いを、まだ調べていないか。
        var needsCorrection: Bool
    }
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

    /// 読みの長さが同じ結果があれば、置き換える。
    mutating func record(
        _ text: String, readingCount: Int, convertedReading: String, needsCorrection: Bool
    ) {
        if results.last?.readingCount == readingCount { results.removeLast() }
        results.append(
            Result(
                readingCount: readingCount, text: text, convertedReading: convertedReading,
                needsCorrection: needsCorrection))
    }

    /// 今の読みを変換した結果が、打ち間違いを調べる前のものか。
    func needsCorrection(for reading: String) -> Bool {
        !isSuspended && results.last?.readingCount == reading.count
            && results.last?.needsCorrection == true
    }

    /// 打ち間違いを調べ終えたことを記録する。
    /// - Returns: 直した読みが、表示中のものと違っていて変換し直す必要があれば true。
    mutating func finishCorrection(reading: String) -> Bool {
        guard let last = results.indices.last else { return false }
        results[last].needsCorrection = false
        return results[last].convertedReading != reading
    }

    mutating func truncate(to count: Int) {
        while let last = results.last, last.readingCount > count { results.removeLast() }
    }

    mutating func suspend() {
        results = []
        isSuspended = true
    }
}
