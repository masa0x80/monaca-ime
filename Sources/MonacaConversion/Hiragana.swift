import Foundation

extension String {
    /// カタカナをひらがなに揃える。
    ///
    /// Foundation の変換は「コーヒー」を「こおひい」にするので、「ー」の前後に分けて変換する。
    var hiragana: String {
        split(separator: "ー", omittingEmptySubsequences: false)
            .map { $0.applyingTransform(.hiraganaToKatakana, reverse: true) ?? String($0) }
            .joined(separator: "ー")
    }
}
