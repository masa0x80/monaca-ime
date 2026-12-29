/// 打鍵を受け取り、確定前のかなを組み立てる。
public struct RomajiComposer: Equatable, Sendable {
    /// かなになった部分。
    private var text: KanaText
    var kana: String { text.kana }
    /// まだかなになっていないローマ字。
    private var pending = ""

    public init() {
        self.init(text: KanaText())
    }

    init(text: KanaText) {
        self.text = text
    }

    public var isEmpty: Bool { text.isEmpty && pending.isEmpty }
    public var displayText: String { text.kana + pending }
    /// 確定するときの文字列。末尾に残った「n」は「ん」とみなす。
    public var committedText: String { flushed.kana }
    /// 残ったローマ字も含めた、確定するときの読み。
    var flushed: KanaText {
        var result = text
        if pending == "n" {
            result.append("ん", keys: pending)
        } else {
            for character in pending { result.append(String(character), keys: String(character)) }
        }
        return result
    }

    public mutating func append(_ character: Character) {
        pending.append(character)
        while let first = pending.first {
            if let converted = RomajiTable.entries[pending] {
                text.append(converted, keys: pending)
                pending = ""
                return
            }
            if RomajiTable.prefixes.contains(pending) { return }

            // これ以上つながらないので、先頭の 1 文字を処理して残りを読み直す。
            let rest = pending.dropFirst()
            let kana =
                if first == "n" {
                    "ん"
                } else if Self.isSokuon(first, before: rest.first) {
                    "っ"
                } else {
                    String(first)
                }
            text.append(kana, keys: String(first))
            pending = String(rest)
        }
    }

    public mutating func deleteBackward() {
        if pending.isEmpty {
            if !text.isEmpty { text.removeLast() }
        } else {
            pending.removeLast()
        }
    }

    /// 「kk」のような子音の連続と「tch」を促音とみなす。
    private static func isSokuon(_ first: Character, before next: Character?) -> Bool {
        guard "bcdfghjklmpqrstvwxyz".contains(first) else { return false }
        return next == first || (first == "t" && next == "c")
    }
}
