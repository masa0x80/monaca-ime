/// 表記と読みの対応。表記に残っているかなを手がかりにする。
struct ReadingAlignment {
    private let text: [Character]
    private let reading: [Character]

    init(text: String, reading: String) {
        self.text = Array(text)
        self.reading = Array(reading)
    }

    /// 読みを clauseCounts の長さで区切ったとき、それぞれに対応する表記。
    /// 位置が 1 つに決まらない区切りは使わず、前後をつなげる。
    func clauses(readingCounts: [Int]) -> [(text: String, readingCount: Int)] {
        var result: [(text: String, readingCount: Int)] = []
        var textStart = 0
        var readingStart = 0
        var readingEnd = 0
        for count in readingCounts {
            readingEnd += count
            let textEnd: Int
            if readingEnd == reading.count {
                textEnd = text.count
            } else {
                let positions = (textStart + 1..<max(text.count, textStart + 1)).filter {
                    matches(textStart..<$0, readingStart..<readingEnd)
                        && matches($0..<text.count, readingEnd..<reading.count)
                }
                guard positions.count == 1 else { continue }
                textEnd = positions[0]
            }
            result.append((String(text[textStart..<textEnd]), readingEnd - readingStart))
            textStart = textEnd
            readingStart = readingEnd
        }
        return result
    }

    /// ひらがなは同じ文字に、それ以外は 1 文字以上の読みに対応するか。
    private func matches(_ textRange: Range<Int>, _ readingRange: Range<Int>) -> Bool {
        // reachable[i] は、ここまでの表記が読みの先頭 i 文字に対応できるか。
        var reachable = [Bool](repeating: false, count: readingRange.count + 1)
        reachable[0] = true
        var previousIsHiragana = true
        for character in text[textRange] {
            let isHiragana = ("ぁ"..."ゖ").contains(character)
            var next = [Bool](repeating: false, count: reachable.count)
            for index in reachable.indices.dropFirst() {
                if isHiragana {
                    next[index] =
                        reachable[index - 1]
                        && reading[readingRange.lowerBound + index - 1] == character
                } else {
                    // 「今日」のように、漢字 1 文字ずつには読みを割り当てられない語もある。
                    next[index] =
                        reachable[index - 1] || next[index - 1]
                        || (!previousIsHiragana && reachable[index])
                }
            }
            reachable = next
            previousIsHiragana = isHiragana
        }
        return reachable[readingRange.count]
    }
}
