/// 打鍵を受け取り、確定前のかなを組み立てる。
public struct RomajiComposer: Equatable, Sendable {
    /// かなになった部分。
    public private(set) var kana = ""
    /// まだかなになっていないローマ字。
    public private(set) var pending = ""

    public init(kana: String = "") {
        self.kana = kana
    }

    public var isEmpty: Bool { kana.isEmpty && pending.isEmpty }
    public var displayText: String { kana + pending }
    /// 確定するときの文字列。末尾に残った「n」は「ん」とみなす。
    public var committedText: String { kana + (pending == "n" ? "ん" : pending) }

    public mutating func append(_ character: Character) {
        pending.append(character)
        while let first = pending.first {
            if let converted = RomajiTable.entries[pending] {
                kana += converted
                pending = ""
                return
            }
            if RomajiTable.prefixes.contains(pending) { return }

            // これ以上つながらないので、先頭の 1 文字を処理して残りを読み直す。
            let rest = pending.dropFirst()
            if first == "n" {
                kana += "ん"
            } else if Self.isSokuon(first, before: rest.first) {
                kana += "っ"
            } else {
                kana.append(first)
            }
            pending = String(rest)
        }
    }

    public mutating func deleteBackward() {
        if pending.isEmpty {
            _ = kana.popLast()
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
