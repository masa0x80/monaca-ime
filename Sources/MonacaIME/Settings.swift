import Foundation

enum Settings {
    private static let liveConversionKey = "LiveConversion"

    /// 打ちながら変換するか。設定していなければオン。
    static var isLiveConversionEnabled: Bool {
        get { UserDefaults.standard.object(forKey: liveConversionKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: liveConversionKey) }
    }
}
