import Foundation

/// 候補を選ばずに直接変換できる文字種。
public enum CharacterForm: Equatable, Sendable {
    case hiragana
    case katakana
    case fullwidthAlphanumeric
    /// 今の表示がカタカナなら半角カタカナ、それ以外は半角英数。
    case halfwidth

    /// - Parameter current: 今表示している文字列。
    func apply(to source: KanaText, current: String) -> String {
        switch self {
        case .hiragana:
            return source.kana
        case .katakana:
            return Self.katakana(source.kana)
        case .fullwidthAlphanumeric:
            return source.keys.applyingTransform(.fullwidthToHalfwidth, reverse: true)
                ?? source.keys
        case .halfwidth:
            let narrow = Self.halfwidth(current)
            return narrow.allSatisfy(\.isASCII) || Self.isHalfwidthKatakana(narrow)
                ? narrow : source.keys
        }
    }

    private static func katakana(_ text: String) -> String {
        text.applyingTransform(.hiraganaToKatakana, reverse: false) ?? text
    }

    /// 半角カタカナの文字を含み、ほかは英数と記号だけか。
    private static func isHalfwidthKatakana(_ text: String) -> Bool {
        let scalars = text.unicodeScalars
        // U+FF61〜U+FF65 は句読点とかぎ括弧、U+FF70 は長音符。
        return scalars.contains { ("\u{FF66}"..."\u{FF9D}").contains($0) && $0 != "\u{FF70}" }
            && scalars.allSatisfy { $0.isASCII || ("\u{FF61}"..."\u{FF9F}").contains($0) }
    }

    private static func halfwidth(_ text: String) -> String {
        text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
    }
}
