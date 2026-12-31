import AppKit
import Carbon

/// 未確定文字がある間だけ、Ctrl + Space を使う macOS の入力ソース切り替えを止める。
///
/// システムのショートカットはキーが IME に届く前に処理されるので、止めておかないと変換に使えない。
/// 公開された API がないため、非公開の関数を使う。見つからなければ何もしない。
enum SystemShortcut {
    /// 「前の入力ソースを選択」と「入力メニューの次のソースを選択」。
    private static let candidates: [Int32] = [60, 61]
    /// 止めたまま終了しても次の起動で戻せるよう、止めているものを記録する。
    private static let suspendedKey = "SuspendedSystemShortcuts"

    private typealias IsEnabled = @convention(c) (Int32) -> Bool
    private typealias SetEnabled = @convention(c) (Int32, Bool) -> Int32
    private typealias GetValue =
        @convention(c) (
            Int32, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt16>,
            UnsafeMutablePointer<UInt32>
        ) -> Int32

    private static let isEnabled = function("CGSIsSymbolicHotKeyEnabled", as: IsEnabled.self)
    private static let setEnabled = function("CGSSetSymbolicHotKeyEnabled", as: SetEnabled.self)
    private static let getValue = function("CGSGetSymbolicHotKeyValue", as: GetValue.self)

    private static var isSuspended = false

    /// 打鍵のたびに呼ばれるので、状態が変わったときだけ切り替える。
    static func suspend(_ suspends: Bool) {
        guard suspends != isSuspended else { return }
        isSuspended = suspends
        guard suspends else { return restore() }
        let targets = candidates.filter { isEnabled?($0) == true && usesControlSpace($0) }
        guard !targets.isEmpty else { return }
        UserDefaults.standard.set(targets.map(Int.init), forKey: suspendedKey)
        for target in targets { _ = setEnabled?(target, false) }
    }

    /// Monaca が止めたものだけを戻す。もともと無効のものには触れない。
    static func restore() {
        guard let targets = UserDefaults.standard.array(forKey: suspendedKey) as? [Int] else {
            return
        }
        for target in targets { _ = setEnabled?(Int32(target), true) }
        UserDefaults.standard.removeObject(forKey: suspendedKey)
    }

    private static func usesControlSpace(_ id: Int32) -> Bool {
        var character: UInt16 = 0
        var keyCode: UInt16 = 0
        var modifiers: UInt32 = 0
        guard getValue?(id, &character, &keyCode, &modifiers) == 0 else { return false }
        return Int(keyCode) == kVK_Space
            && NSEvent.ModifierFlags(rawValue: UInt(modifiers))
                .intersection([.command, .control, .option, .shift]) == .control
    }

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        // RTLD_DEFAULT。読み込み済みのフレームワークから探す。
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
    }
}
