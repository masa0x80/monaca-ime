import Testing

@testable import MonacaCore

@Test(arguments: [
    ("", [60, 61]),
    ("suspended_shortcuts = []", []),
    ("# コメント\nunknown = 1\nsuspended_shortcuts = [\n  60, # 前の入力ソース\n  64,\n]\n", [60, 64]),
])
func readsConfiguration(toml: String, expected: [Int32]) throws {
    #expect(try Configuration(toml: toml).suspendedShortcuts == expected)
}

@Test(arguments: ["suspended_shortcuts = [60", #"suspended_shortcuts = "60""#])
func rejectsInvalidConfiguration(toml: String) {
    #expect(throws: (any Error).self) { try Configuration(toml: toml) }
}

@Test func readsDelays() throws {
    let standard = try Configuration(toml: "")
    #expect(standard.conversionDelay == 120)
    #expect(standard.typoCorrectionDelay == 300)
    let custom = try Configuration(toml: "conversion_delay_ms = 50\ntypo_correction_delay_ms = -1")
    #expect(custom.conversionDelay == 50)
    #expect(custom.typoCorrectionDelay == 0)
}
