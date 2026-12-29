/// ローマ字の打ち間違いを、打鍵の列を直して訂正する。
///
/// 直し方の候補を作り、読みの自然さを比べて選ぶ。打つたびに呼ばれるので、直近の打鍵だけを調べる。
struct TypoCorrector {
    /// 末尾からこの打鍵数までは、続きしだいで直し方が変わるので調べ直す。
    private static let window = 8
    /// 読みがかなとして成り立っているときは、自然さがこれだけ上がる場合に限って直す。
    /// 正しい文を直してしまわないよう、実測で決めた。
    private static let requiredGain = 14.0
    private static let insertionCost = 1.5
    private static let deletionCost = 2.0
    private static let substitutionCost = 2.0

    private static let neighbors: [Character: [Character]] = {
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map(Array.init)
        var result: [Character: [Character]] = [:]
        for (y, row) in rows.enumerated() {
            for (x, key) in row.enumerated() {
                for (dy, dx) in [(0, -1), (0, 1), (-1, 0), (-1, 1), (1, -1), (1, 0)]
                where rows.indices.contains(y + dy) && rows[y + dy].indices.contains(x + dx) {
                    result[key, default: []].append(rows[y + dy][x + dx])
                }
            }
        }
        return result
    }()

    /// 自然さを比べるときに、調べ終えた部分から文脈として添える文字数。
    private static let contextCount = 6

    /// 調べ終えた先頭部分の、打ったままの打鍵と、直した打鍵。かなの境目で終わる。
    private var settled: (typed: [Character], fixed: [Character]) = ([], [])

    /// - Parameter plausibility: 読みの自然さ。大きいほど自然で、わからなければ nil。
    /// - Returns: 直した読み。直すところがなければ nil。
    mutating func correct(
        _ source: KanaText, plausibility: (String) -> Double?
    ) -> KanaText? {
        let typed = Array(source.keys)
        // 大文字があれば英単語を打っている。編集して打鍵と読みが合わなくなったものも扱わない。
        guard !typed.contains(where: \.isUppercase), Self.parse(typed).kana == source.kana else {
            return nil
        }
        if !typed.starts(with: settled.typed) { settled = ([], []) }
        var fixed = settled.fixed + typed.dropFirst(settled.typed.count)
        let start = settled.fixed.count
        let skipped = max(Self.parse(settled.fixed).kana.count - Self.contextCount, 0)
        let score = { (kana: String) in plausibility(String(kana.dropFirst(skipped))) }
        // 1 つ直すと、次の間違いが見つかることがある。
        for _ in 0..<2 {
            guard let next = Self.fix(fixed, from: start, plausibility: score) else { break }
            fixed = next
        }
        let result = Self.parse(fixed)
        if let count = result.unitPositions.last(where: { $0 <= fixed.count - Self.window }),
            count > start, typed.count >= fixed.count - count,
            typed.suffix(fixed.count - count) == fixed.suffix(fixed.count - count)
        {
            let tail = fixed.count - count
            settled = (Array(typed.dropLast(tail)), Array(fixed.dropLast(tail)))
        }
        return fixed == typed ? nil : result
    }

    /// start 以降にある間違いを 1 つ直す。
    private static func fix(
        _ keys: [Character], from start: Int, plausibility: (String) -> Double?
    ) -> [Character]? {
        func best(
            _ edits: [(keys: [Character], cost: Double)]
        ) -> (keys: [Character], score: Double)? {
            var seen: Set<String> = [parse(keys).kana]
            var result: (keys: [Character], score: Double)?
            for edit in edits {
                let kana = parse(edit.keys).kana
                guard seen.insert(kana).inserted, let value = plausibility(kana) else { continue }
                let score = value - edit.cost
                if score > result?.score ?? -.infinity { result = (edit.keys, score) }
            }
            return result
        }

        if let position = leftover(in: keys, from: start) {
            // 続きがないうちは、これから打つ文字の一部かもしれない。
            guard position < keys.count - 1 else { return nil }
            let near = max(position - 1, start)..<min(position + 3, keys.count)
            let edits = edits(of: keys, at: near).filter {
                leftover(in: $0.keys, from: start).map { $0 > position + 2 } ?? true
            }
            return best(edits)?.keys
        }
        // かなとして成り立っているので、ありがちな入れ替えだけを疑う。
        let swaps = swaps(of: keys, at: start..<keys.count).filter {
            leftover(in: $0.keys, from: start) == nil
        }
        guard !swaps.isEmpty, let current = plausibility(parse(keys).kana), let found = best(swaps),
            found.score - current >= requiredGain
        else { return nil }
        return found.keys
    }

    private static func swaps(
        of keys: [Character], at range: Range<Int>
    ) -> [(keys: [Character], cost: Double)] {
        range.compactMap { index in
            guard index + 1 < keys.count, keys[index] != keys[index + 1],
                keys[index].isLetter, keys[index + 1].isLetter
            else { return nil }
            var edited = keys
            edited.swapAt(index, index + 1)
            return (edited, 0)
        }
    }

    /// 入れ替え、余分、抜け、隣のキーの順に、起こりやすい間違いを直したもの。
    private static func edits(
        of keys: [Character], at range: Range<Int>
    ) -> [(keys: [Character], cost: Double)] {
        var result = swaps(of: keys, at: range)
        for index in range {
            var edited = keys
            edited.remove(at: index)
            result.append((edited, deletionCost))
            for vowel in "aiueo" {
                edited = keys
                edited.insert(vowel, at: index + 1)
                result.append((edited, insertionCost))
            }
            for neighbor in neighbors[keys[index]] ?? [] {
                edited = keys
                edited[index] = neighbor
                result.append((edited, substitutionCost))
            }
        }
        return result
    }

    private static func parse(_ keys: [Character]) -> KanaText {
        var composer = RomajiComposer()
        for key in keys { composer.append(key) }
        return composer.flushed
    }

    /// かなにならずに残った最初のローマ字の、打鍵の列での位置。
    private static func leftover(in keys: [Character], from start: Int) -> Int? {
        parse(keys).leftoverPositions.first { $0 >= start }
    }
}
