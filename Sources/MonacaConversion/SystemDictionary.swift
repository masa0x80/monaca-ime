import Foundation
import SQLite3
import os

/// macOSの「ユーザ辞書」（システム設定の「キーボード」で登録した単語）。読むだけで、書き込まない。
///
/// 公開されている`NSUserDictionaryReplacementItems`には、ひらがなの読みの単語が入らない。
/// そのため、保存先のデータベースを直接読む。
enum SystemDictionary {
    private static let logger = Logger(
        subsystem: "io.github.masa0x80.inputmethod.Monaca", category: "dictionary")

    /// 登録されている単語をすべて読む。
    /// - Returns: 読めなければnil。データベースがまだなければ空。
    static func load(_ url: URL) -> [UserDictionary.Entry]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        var database: OpaquePointer?
        var statement: OpaquePointer?
        defer {
            sqlite3_finalize(statement)
            sqlite3_close(database)
        }
        let query = """
            SELECT ZSHORTCUT, ZPHRASE FROM ZTEXTREPLACEMENTENTRY
            WHERE COALESCE(ZWASDELETED, 0) = 0 ORDER BY Z_PK
            """
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
            sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK
        else {
            logError(database)
            return nil
        }
        var entries: [UserDictionary.Entry] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            if let shortcut = sqlite3_column_text(statement, 0),
                let phrase = sqlite3_column_text(statement, 1)
            {
                let reading = String(cString: shortcut).trimmingCharacters(in: .whitespaces)
                let word = String(cString: phrase)
                if !reading.isEmpty, !word.isEmpty {
                    entries.append(.init(reading: reading.hiragana, word: word))
                }
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else {
            logError(database)
            return nil
        }
        let count = entries.count
        logger.notice("macOSのユーザ辞書から\(count)件を読みました")
        return entries
    }

    private static func logError(_ database: OpaquePointer?) {
        let message = String(cString: sqlite3_errmsg(database))
        logger.error("macOSのユーザ辞書を読めません: \(message, privacy: .public)")
    }
}
