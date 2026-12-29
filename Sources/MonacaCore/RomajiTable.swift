/// ローマ字かな対応表。どのキーも、ほかのキーの先頭部分にはならない。
enum RomajiTable {
    static let entries: [String: String] = {
        var table: [String: String] = [
            "a": "あ", "i": "い", "u": "う", "e": "え", "o": "お",
            "nn": "ん", "n'": "ん", "xn": "ん",
            "shi": "し", "chi": "ち", "tsu": "つ", "fu": "ふ", "ji": "じ",
            "ltu": "っ", "xtu": "っ", "ltsu": "っ", "xtsu": "っ",
            "lya": "ゃ", "lyu": "ゅ", "lyo": "ょ", "xya": "ゃ", "xyu": "ゅ", "xyo": "ょ",
            "lwa": "ゎ", "xwa": "ゎ", "lka": "ヵ", "xka": "ヵ", "lke": "ヶ", "xke": "ヶ",
            "wha": "うぁ", "whi": "うぃ", "whe": "うぇ", "who": "うぉ",
            "wi": "うぃ", "we": "うぇ", "wyi": "ゐ", "wye": "ゑ",
            "tsa": "つぁ", "tsi": "つぃ", "tse": "つぇ", "tso": "つぉ",
            "twu": "とぅ", "dwu": "どぅ",
            "-": "ー", ",": "、", ".": "。", "[": "「", "]": "」", "/": "・",
            "~": "〜", "!": "！", "?": "？",
            "@": "＠", "#": "＃", "$": "＄", "%": "％", "^": "＾", "&": "＆", "*": "＊",
            "(": "（", ")": "）", "{": "｛", "}": "｝", "<": "＜", ">": "＞",
            "_": "＿", "=": "＝", "+": "＋", "|": "｜", "\\": "＼", "¥": "￥",
            ";": "；", ":": "：", "\"": "”", "'": "’", "`": "｀",
            "zh": "←", "zj": "↓", "zk": "↑", "zl": "→",
            "z.": "…", "z/": "・", "z-": "〜", "z[": "『", "z]": "』",
        ]
        // 子音 + a, i, u, e, o。「_」は対応なし。
        let rows: [(String, String)] = [
            ("k", "か き く け こ"), ("g", "が ぎ ぐ げ ご"),
            ("s", "さ し す せ そ"), ("z", "ざ じ ず ぜ ぞ"),
            ("t", "た ち つ て と"), ("d", "だ ぢ づ で ど"),
            ("n", "な に ぬ ね の"), ("h", "は ひ ふ へ ほ"),
            ("b", "ば び ぶ べ ぼ"), ("p", "ぱ ぴ ぷ ぺ ぽ"),
            ("m", "ま み む め も"), ("y", "や _ ゆ いぇ よ"),
            ("r", "ら り る れ ろ"), ("w", "わ _ う _ を"),
            ("f", "ふぁ ふぃ _ ふぇ ふぉ"), ("v", "ゔぁ ゔぃ ゔ ゔぇ ゔぉ"),
            ("j", "じゃ _ じゅ じぇ じょ"), ("q", "くぁ くぃ く くぇ くぉ"),
            ("l", "ぁ ぃ ぅ ぇ ぉ"), ("x", "ぁ ぃ ぅ ぇ ぉ"),
            ("sh", "しゃ _ しゅ しぇ しょ"), ("ch", "ちゃ _ ちゅ ちぇ ちょ"),
            ("th", "てゃ てぃ てゅ てぇ てょ"), ("dh", "でゃ でぃ でゅ でぇ でょ"),
        ]
        // 子音 + y + 母音。
        let youon: [(String, String)] = [
            ("ky", "き"), ("gy", "ぎ"), ("sy", "し"), ("zy", "じ"), ("jy", "じ"),
            ("ty", "ち"), ("cy", "ち"), ("dy", "ぢ"), ("ny", "に"), ("hy", "ひ"),
            ("by", "び"), ("py", "ぴ"), ("my", "み"), ("ry", "り"), ("fy", "ふ"), ("vy", "ゔ"),
        ]
        let vowels = ["a", "i", "u", "e", "o"]
        for (consonant, row) in rows {
            for (vowel, kana) in zip(vowels, row.split(separator: " ")) where kana != "_" {
                table[consonant + vowel] = String(kana)
            }
        }
        for (consonant, kana) in youon {
            for (vowel, small) in zip(vowels, ["ゃ", "ぃ", "ゅ", "ぇ", "ょ"]) {
                table[consonant + vowel] = kana + small
            }
        }
        return table
    }()

    /// かなから引く、最も短い綴り。
    static let standardKeys: [String: String] = entries.reduce(into: [:]) { result, entry in
        let (keys, kana) = entry
        if let current = result[kana], (current.count, current) <= (keys.count, keys) { return }
        result[kana] = keys
    }

    /// 入力途中とみなせる文字列（各キーの真の接頭辞）。
    static let prefixes: Set<String> = Set(
        entries.keys.flatMap { key in (0..<key.count).dropFirst().map { String(key.prefix($0)) } }
    )
}
