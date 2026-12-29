import Foundation
import Testing

@testable import MonacaConversion

private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "monaca-history-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory)
}

@Test func keepsLatestChoicePerReading() throws {
    try withTemporaryDirectory { directory in
        var history = ChoiceHistory(directoryURL: directory)
        history.record("記者", for: "きしゃ")
        history.record("汽車", for: "きしゃ")
        #expect(history["きしゃ"] == "汽車")
        #expect(ChoiceHistory(directoryURL: directory)["きしゃ"] == "汽車")
        history.removeAll()
        #expect(history["きしゃ"] == nil)
        #expect(ChoiceHistory(directoryURL: directory)["きしゃ"] == nil)
    }
}

@Test func brokenFileStartsEmpty() throws {
    try withTemporaryDirectory { directory in
        try Data("{".utf8).write(to: directory.appending(path: "choices.json"))
        var history = ChoiceHistory(directoryURL: directory)
        #expect(history["きしゃ"] == nil)
        history.record("汽車", for: "きしゃ")
        #expect(ChoiceHistory(directoryURL: directory)["きしゃ"] == "汽車")
    }
}
