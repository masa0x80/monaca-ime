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

    /// ひとまとまりの打鍵が始まる、keys での位置。
    var unitPositions: [Int] {
        var position = 0
        return units.map { unit in
            defer { position += unit.keys.count }
            return position
        }
    }

    /// かなにならずに残ったローマ字の、keys での位置。
    var leftoverPositions: [Int] {
        zip(units, unitPositions).compactMap { unit, position in
            unit.kana.first.map { ("a"..."z").contains($0) } == true ? position : nil
        }
    }

    mutating func append(_ kana: String, keys: String) {
        units.append(Unit(kana: kana, keys: keys))
    }

    mutating func append(_ other: KanaText) {
        units += other.units
    }

    /// 末尾に続く、かなにならずに残ったローマ字。
    var trailingLeftover: String {
        String(kana.reversed().prefix { ("a"..."z").contains($0) }.reversed())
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
