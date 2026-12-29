import Foundation

enum Settings {
    private static let liveConversionKey = "LiveConversion"
    private static let predictionKey = "Prediction"

    /// 打ちながら変換するか。設定していなければオン。
    static var isLiveConversionEnabled: Bool {
        get { UserDefaults.standard.object(forKey: liveConversionKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: liveConversionKey) }
    }

    /// 打っている間に予測候補を出すか。設定していなければオン。
    static var isPredictionEnabled: Bool {
        get { UserDefaults.standard.object(forKey: predictionKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: predictionKey) }
    }
}
