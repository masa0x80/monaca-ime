import Foundation
import MonacaConversion
import MonacaCore
import os

/// 全入力欄で共有する変換器。IMK はメインスレッドで呼ばれるため、排他制御はしない。
enum Converter {
    static let shared: any KanaKanjiConverting = {
        let url = Bundle.main.resourceURL?.appending(path: "Dictionary", directoryHint: .isDirectory)
        if let url, let converter = AzooKeyConverter(dictionaryURL: url) { return converter }
        Logger(subsystem: "io.github.masa0x80.inputmethod.Monaca", category: "conversion")
            .error("辞書がないため、漢字変換は使えません")
        return NoConverter()
    }()
}

/// 辞書を読めないときの代わり。かな入力だけは続けられる。
private struct NoConverter: KanaKanjiConverting {
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] { [] }
}
