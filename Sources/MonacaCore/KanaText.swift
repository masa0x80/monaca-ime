/// 読みと、それを入力したときの打鍵の組。英数に戻せるように打鍵も覚えておく。
struct KanaText: Equatable, Sendable {
    private struct Unit: Equatable, Sendable {
        var kana: String
        var keys: String
    }

    private var units: [Unit] = []

    var kana: String { units.map(\.kana).joined() }
    var keys: String { units.map(\.keys).joined() }
    var isEmpty: Bool { units.isEmpty }

    mutating func append(_ kana: String, keys: String) {
        units.append(Unit(kana: kana, keys: keys))
    }

    mutating func append(_ other: KanaText) {
        units += other.units
    }

    mutating func removeLast() {
        self = split(at: kana.count - 1).head
    }

    /// かなの文字数で前後に分ける。
    ///
    /// 「きゃ」（kya）の途中で分けるときは、打鍵を分けられないので標準的な綴りで補う。
    func split(at count: Int) -> (head: KanaText, tail: KanaText) {
        var head = KanaText()
        var tail = KanaText()
        var remaining = count
        for unit in units {
            let length = unit.kana.count
            if remaining >= length {
                head.units.append(unit)
            } else if remaining <= 0 {
                tail.units.append(unit)
            } else {
                let front = String(unit.kana.prefix(remaining))
                let back = String(unit.kana.dropFirst(remaining))
                head.append(front, keys: Self.standardKeys(for: front))
                tail.append(back, keys: Self.standardKeys(for: back))
            }
            remaining -= length
        }
        return (head, tail)
    }

    private static func standardKeys(for kana: String) -> String {
        RomajiTable.standardKeys[kana]
            ?? kana.map { RomajiTable.standardKeys[String($0)] ?? String($0) }.joined()
    }
}
