import Carbon
import Foundation

enum InputSource {
    /// 入力ソースとして登録し、無効になっているものを有効にする。すべて有効なら true。
    static func registerAndEnable(bundleIdentifier: String) -> Bool {
        let status = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
        guard status == noErr else {
            print("入力ソースを登録できませんでした (\(status))")
            return false
        }
        let filter = [kTISPropertyBundleID as String: bundleIdentifier] as CFDictionary
        let sources =
            TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] ?? []
        var succeeded = !sources.isEmpty
        for source in sources where !isEnabled(source) {
            let status = TISEnableInputSource(source)
            if status == noErr {
                print("入力ソースを有効にしました")
            } else {
                print("入力ソースを有効にできませんでした (\(status))")
                succeeded = false
            }
        }
        return succeeded
    }

    private static func isEnabled(_ source: TISInputSource) -> Bool {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled)
        else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
    }
}
