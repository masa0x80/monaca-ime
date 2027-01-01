import Foundation
import SQLite3
import Testing

@testable import MonacaConversion

/// macOSの「ユーザ辞書」と同じ形のデータベース。開いている間、変更は-walに残る。
final class SystemDictionaryFixture {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "monaca-sysdict-\(UUID().uuidString)", directoryHint: .isDirectory)
    var url: URL { directory.appending(path: "TextReplacements.db") }
    private var database: OpaquePointer?

    init() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(sqlite3_open(url.path, &database) == SQLITE_OK)
        try execute(
            """
            PRAGMA journal_mode = WAL;
            CREATE TABLE ZTEXTREPLACEMENTENTRY (
                Z_PK INTEGER PRIMARY KEY, ZWASDELETED INTEGER, ZPHRASE VARCHAR, ZSHORTCUT VARCHAR);
            """)
    }

    deinit {
        sqlite3_close(database)
        try? FileManager.default.removeItem(at: directory)
    }

    func execute(_ sql: String) throws {
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }

    func add(_ reading: String, _ word: String, deleted: Bool = false) throws {
        try execute(
            """
            INSERT INTO ZTEXTREPLACEMENTENTRY (ZWASDELETED, ZPHRASE, ZSHORTCUT)
            VALUES (\(deleted ? 1 : 0), '\(word)', '\(reading)');
            """)
    }
}

@Test func readsSystemDictionary() throws {
    let fixture = try SystemDictionaryFixture()
    try fixture.add("モナカ", "Monaca")
    try fixture.add("けした", "消した", deleted: true)
    try fixture.add("☻", "(^^)")
    #expect(
        SystemDictionary.load(fixture.url) == [
            .init(reading: "もなか", word: "Monaca"), .init(reading: "☻", word: "(^^)"),
        ])
    try fixture.execute("ALTER TABLE ZTEXTREPLACEMENTENTRY RENAME TO OTHER;")
    #expect(SystemDictionary.load(fixture.url) == nil)
}

@Test func missingSystemDictionaryHasNoEntries() {
    #expect(SystemDictionary.load(URL(filePath: "/nonexistent/TextReplacements.db")) == [])
}
