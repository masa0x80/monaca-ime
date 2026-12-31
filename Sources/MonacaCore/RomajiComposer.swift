/// 打鍵を受け取り、確定前のかなを組み立てる。
public struct RomajiComposer: Equatable, Sendable {
    /// かなになった部分。カーソルの後ろも含む。
    ///
    /// カーソルの位置で分けると「きゃ」の打鍵が崩れるので、編集するときまで分けない。
    private var text: KanaText
    /// カーソルより前にある、かなの文字数。
    private var cursor: Int
    /// まだかなになっていないローマ字。カーソルの直前にある。
    private var pending = ""

    public init() {
        self.init(text: KanaText())
    }

    /// カーソルは末尾に置く。
    init(text: KanaText) {
        self.text = text
        cursor = text.kana.count
        resumePending()
    }

    /// カーソルより前の、かなになった部分。
    var kana: String { String(text.kana.prefix(cursor)) }
    /// カーソルより前の、かなになった部分を打鍵とともに取り出したもの。
    var source: KanaText { text.split(at: cursor).head }
    public var isEmpty: Bool { text.isEmpty && pending.isEmpty }
    public var displayText: String { textBeforeCursor + textAfterCursor }
    var textAfterCursor: String { String(text.kana.dropFirst(cursor)) }
    public var textBeforeCursor: String { kana + pending }
    var isCursorAtEnd: Bool { cursor == text.kana.count }
    /// 確定するときの文字列。末尾に残った「n」は「ん」とみなす。
    public var committedText: String { flushed.kana }
    /// 残ったローマ字も含めた、確定するときの読み。
    var flushed: KanaText {
        var result = self
        result.flush()
        return result.text
    }

    private mutating func flush() {
        let keys = pending
        pending = ""
        if keys == "n" {
            insert("ん", keys: keys)
        } else {
            for character in keys { insert(String(character), keys: String(character)) }
        }
    }

    private mutating func insert(_ kana: String, keys: String) {
        let (head, tail) = text.split(at: cursor)
        text = head
        text.append(kana, keys: keys)
        text.append(tail)
        cursor += kana.count
    }

    /// カーソルの直前の count 文字を消す。
    private mutating func removeBeforeCursor(_ count: Int) {
        let (head, tail) = text.split(at: cursor)
        cursor -= count
        text = head.split(at: cursor).head
        text.append(tail)
    }

    /// カーソルの直前に残ったローマ字を入力途中に戻し、続きを打てばかなになるようにする。
    private mutating func resumePending() {
        guard pending.isEmpty else { return }
        var keys = source.trailingLeftover[...]
        while !keys.isEmpty, !RomajiTable.prefixes.contains(String(keys)) { keys.removeFirst() }
        guard !keys.isEmpty else { return }
        removeBeforeCursor(keys.count)
        pending = String(keys)
    }

    /// カーソルを動かす。端で止まる。入力途中のローマ字は、確定するときと同じように区切る。
    mutating func moveCursor(by offset: Int) {
        flush()
        cursor = min(max(cursor + offset, 0), text.kana.count)
        resumePending()
    }

    mutating func moveCursorToStart() {
        flush()
        cursor = 0
    }

    mutating func moveCursorToEnd() {
        guard !isCursorAtEnd else { return }
        flush()
        cursor = text.kana.count
        resumePending()
    }

    public mutating func append(_ character: Character) {
        pending.append(character)
        while let first = pending.first {
            if let converted = RomajiTable.entries[pending] {
                insert(converted, keys: pending)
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
            insert(kana, keys: String(first))
            pending = String(rest)
        }
    }

    /// 英文の単語の区切りとして、半角の空白を入れる。
    mutating func appendSpace() {
        flush()
        insert(" ", keys: " ")
    }

    /// カーソルの直前を消す。カーソルが先頭にあれば何もしない。
    public mutating func deleteBackward() {
        if pending.isEmpty {
            if cursor > 0 { removeBeforeCursor(1) }
        } else {
            pending.removeLast()
        }
        resumePending()
    }

    /// カーソルの直後を消す。カーソルが末尾にあれば何もしない。
    mutating func deleteForward() {
        guard !isCursorAtEnd else { return }
        let (head, tail) = text.split(at: cursor)
        text = head
        text.append(tail.split(at: 1).tail)
    }

    /// カーソルの直前の単語を消す。入力途中のローマ字があれば、それだけを消す。
    /// - Parameter lastWordCount: 読みの末尾にある単語の文字数を返す。
    mutating func deleteWordBackward(lastWordCount: (String) -> Int) {
        if !pending.isEmpty {
            pending = ""
        } else if cursor > 0 {
            removeBeforeCursor(min(max(lastWordCount(kana), 1), cursor))
        }
        resumePending()
    }

    /// 「kk」のような子音の連続と「tch」を促音とみなす。
    private static func isSokuon(_ first: Character, before next: Character?) -> Bool {
        guard "bcdfghjklmpqrstvwxyz".contains(first) else { return false }
        return next == first || (first == "t" && next == "c")
    }
}
