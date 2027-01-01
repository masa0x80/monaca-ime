/// ローマ字の打ち間違いを、打鍵の列を直して訂正する。
///
/// 直し方の候補を作り、読みの自然さを比べて選ぶ。時間がかかるので、調べ終えた部分は調べ直さない。
struct TypoCorrector {
    /// 調べる読みの数が上限に達した。続きは、もう一度呼ぶと調べる。
    struct Incomplete: Error {}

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

    /// 最後に調べた打鍵と、それを直した打鍵。
    private var latest: (typed: [Character], fixed: [Character]) = ([], [])
    /// 求めた自然さ。途中でやめたときに、続きから調べられるようにする。
    private var scores: [String: Double?] = [:]

    /// 直せる入力なら、その打鍵。
    private static func correctableKeys(of source: KanaText) -> [Character]? {
        let typed = Array(source.keys)
        // 大文字があれば英単語を打っている。編集して打鍵と読みが合わなくなったものも扱わない。
        guard !typed.contains(where: \.isUppercase), parse(typed).kana == source.kana else {
            return nil
        }
        return typed
    }

    /// まだ調べ終えていない打鍵の数。
    func unsettledCount(of source: KanaText) -> Int {
        let typed = Array(source.keys)
        return typed.count - (typed.starts(with: settled.typed) ? settled.typed.count : 0)
    }

    /// 新しく調べずに、前に見つけた間違いだけを直した読み。なければ nil。
    func reapply(to source: KanaText) -> KanaText? {
        guard latest.fixed != latest.typed, let typed = Self.correctableKeys(of: source),
            typed.starts(with: latest.typed)
        else { return nil }
        return Self.parse(latest.fixed + typed.dropFirst(latest.typed.count))
    }

    /// - Parameters:
    ///   - limit: 一度に自然さを求める読みの数。超えると Incomplete を投げる。
    ///   - plausibility: 読みの自然さ。大きいほど自然で、わからなければ nil。
    /// - Returns: 直した読み。直すところがなければ nil。
    mutating func correct(
        _ source: KanaText, limit: Int = .max, plausibility: (String) -> Double?
    ) throws -> KanaText? {
        guard let typed = Self.correctableKeys(of: source) else { return nil }
        if !typed.starts(with: settled.typed) { settled = ([], []) }
        var fixed = settled.fixed + typed.dropFirst(settled.typed.count)
        let start = settled.fixed.count
        let skipped = max(Self.parse(settled.fixed).kana.count - Self.contextCount, 0)
        var known = scores
        defer { scores = known }
        var count = 0
        let score = { (kana: String) throws -> Double? in
            let reading = String(kana.dropFirst(skipped))
            if let value = known[reading] { return value }
            guard count < limit else { throw Incomplete() }
            count += 1
            let value = plausibility(reading)
            known.updateValue(value, forKey: reading)
            return value
        }
        // 1 つ直すと、次の間違いが見つかることがある。
        for _ in 0..<2 {
            guard let next = try Self.fix(fixed, from: start, plausibility: score) else { break }
            fixed = next
        }
        latest = (typed, fixed)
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
        _ keys: [Character], from start: Int, plausibility: (String) throws -> Double?
    ) throws -> [Character]? {
        func best(
            _ edits: [(keys: [Character], cost: Double)]
        ) throws -> (keys: [Character], score: Double)? {
            var seen: Set<String> = [parse(keys).kana]
            var result: (keys: [Character], score: Double)?
            for edit in edits {
                let kana = parse(edit.keys).kana
                guard seen.insert(kana).inserted, let value = try plausibility(kana) else { continue }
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
            return try best(edits)?.keys
        }
        // かなとして成り立っているので、ありがちな入れ替えだけを疑う。
        let swaps = swaps(of: keys, at: start..<keys.count).filter {
            leftover(in: $0.keys, from: start) == nil
        }
        guard !swaps.isEmpty, let current = try plausibility(parse(keys).kana),
            let found = try best(swaps),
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
