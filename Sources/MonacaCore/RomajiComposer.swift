/// 打鍵を受け取り、確定前のかなを組み立てる。
public struct RomajiComposer: Equatable, Sendable {
    /// カーソルより前の、かなになった部分。
    private var text: KanaText
    var kana: String { text.kana }
    /// まだかなになっていないローマ字。カーソルの直前にある。
    private var pending = ""
    /// カーソルより後ろの部分。
    private var trailing = KanaText()

    public init() {
        self.init(text: KanaText())
    }

    init(text: KanaText) {
        self.text = text
    }

    public var isEmpty: Bool { text.isEmpty && pending.isEmpty && trailing.isEmpty }
    public var displayText: String { textBeforeCursor + trailing.kana }
    public var textBeforeCursor: String { text.kana + pending }
    var isCursorAtEnd: Bool { trailing.isEmpty }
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
        result.append(trailing)
        return result
    }

    /// 入力途中のローマ字は、確定するときと同じように区切ってから動かす。
    mutating func moveCursorToStart() {
        trailing = flushed
        text = KanaText()
        pending = ""
    }

    mutating func moveCursorToEnd() {
        guard !isCursorAtEnd else { return }
        self = RomajiComposer(text: flushed)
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

    /// カーソルの直前を消す。カーソルが先頭にあれば何もしない。
    public mutating func deleteBackward() {
        if pending.isEmpty {
            if !text.isEmpty { text.removeLast() }
        } else {
            pending.removeLast()
        }
    }

    /// カーソルの直後を消す。カーソルが末尾にあれば何もしない。
    mutating func deleteForward() {
        if !trailing.isEmpty { trailing = trailing.split(at: 1).tail }
    }

    /// カーソルの直前の単語を消す。入力途中のローマ字があれば、それだけを消す。
    /// - Parameter lastWordCount: 読みの末尾にある単語の文字数を返す。
    mutating func deleteWordBackward(lastWordCount: (String) -> Int) {
        if !pending.isEmpty {
            pending = ""
        } else if !text.isEmpty {
            let count = kana.count
            text = text.split(at: count - min(max(lastWordCount(kana), 1), count)).head
        }
    }

    /// 「kk」のような子音の連続と「tch」を促音とみなす。
    private static func isSokuon(_ first: Character, before next: Character?) -> Bool {
        guard "bcdfghjklmpqrstvwxyz".contains(first) else { return false }
        return next == first || (first == "t" && next == "c")
    }
}
