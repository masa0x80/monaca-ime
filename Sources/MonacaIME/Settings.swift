import Foundation
import MonacaCore
import os

enum Settings {
    private static let configurationURL = URL.homeDirectory
        .appending(path: ".config/monaca-ime/config.toml", directoryHint: .notDirectory)

    /// 設定ファイルの今の内容。ファイルがないときや読めないときは既定値になる。
    static var configuration: Configuration {
        guard let text = try? String(contentsOf: configurationURL, encoding: .utf8) else { return Configuration() }
        do {
            return try Configuration(toml: text)
        } catch {
            Logger(subsystem: "io.github.masa0x80.inputmethod.Monaca", category: "settings")
                .error("設定ファイルを読めないため、既定値を使います: \(error)")
            return Configuration()
        }
    }

    private static let liveConversionKey = "LiveConversion"
    private static let predictionKey = "Prediction"
    private static let typoCorrectionKey = "TypoCorrection"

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

    /// 打ち間違いを直して変換するか。設定していなければオン。
    static var isTypoCorrectionEnabled: Bool {
        get { UserDefaults.standard.object(forKey: typoCorrectionKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: typoCorrectionKey) }
    }
}
