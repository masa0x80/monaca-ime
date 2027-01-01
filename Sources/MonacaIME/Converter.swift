import Foundation
import MonacaConversion
import MonacaCore
import os

/// 全入力欄で共有する変換器。IMK はメインスレッドで呼ばれるため、排他制御はしない。
enum Converter {
    static let shared: any KanaKanjiConverting = {
        let logger = Logger(
            subsystem: "io.github.masa0x80.inputmethod.Monaca", category: "conversion")
        let model = Bundle.main.url(forResource: "zenz", withExtension: "gguf")
        if model == nil { logger.error("zenz のモデルがないため、辞書だけで変換します") }
        let url = Bundle.main.resourceURL?.appending(path: "Dictionary", directoryHint: .isDirectory)
        let learning = learningDirectory()
        if learning == nil { logger.error("学習データの保存先を用意できないため、学習しません") }
        // 上限 5 は AJIMEE-Bench での実測による。10 にしても正解はほぼ増えず、遅くなる。
        if let url,
            let converter = AzooKeyConverter(
                dictionaryURL: url, modelURL: model, inferenceLimit: 5,
                learningDirectoryURL: learning,
                userDictionaryURLs: [localDictionaryURL, userDictionaryURL],
                systemDictionaryURL: systemDictionaryURL)
        {
            return converter
        }
        logger.error("辞書がないため、漢字変換は使えません")
        return NoConverter()
    }()

    private static let supportDirectory = URL.applicationSupportDirectory
        .appending(path: "Monaca", directoryHint: .isDirectory)
    static let userDictionaryURL = supportDirectory.appending(path: "dictionary.tsv")
    /// この Mac だけで使う辞書。同じ読みなら、ユーザー辞書より優先する。
    static let localDictionaryURL = URL.homeDirectory
        .appending(path: ".local/share/monaca-ime/dictionary.tsv", directoryHint: .notDirectory)

    /// システム設定の「キーボード」で登録する、macOSの「ユーザ辞書」。
    private static let systemDictionaryURL = URL.libraryDirectory
        .appending(path: "KeyboardServices/TextReplacements.db", directoryHint: .notDirectory)

    /// 入力した言葉が残るので、ほかのユーザーからは読めないようにする。
    private static func learningDirectory() -> URL? {
        let url = supportDirectory.appending(path: "Learning", directoryHint: .isDirectory)
        let permissions: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        do {
            for directory in [supportDirectory, url] {
                try FileManager.default.createDirectory(
                    at: directory, withIntermediateDirectories: true)
                try FileManager.default.setAttributes(permissions, ofItemAtPath: directory.path)
            }
            return url
        } catch {
            return nil
        }
    }
}

/// 辞書を読めないときの代わり。かな入力だけは続けられる。
private struct NoConverter: KanaKanjiConverting {
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] { [] }
}
