import AppKit
import Carbon
import InputMethodKit

guard let bundleIdentifier = Bundle.main.bundleIdentifier,
    let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
else {
    fatalError("MonacaIME.app として起動してください")
}

// インストール時に使う。登録と有効化だけをして終了する。
if CommandLine.arguments.contains("--enable-input-source") {
    exit(InputSource.registerAndEnable(bundleIdentifier: bundleIdentifier) ? 0 : 1)
}

let application = NSApplication.shared
// 前回、止めたまま終了していれば戻す。
SystemShortcut.restore()
TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
let server = IMKServer(name: connectionName, bundleIdentifier: bundleIdentifier)
// 最初の変換が遅くならないよう、辞書を先に読んでおく。
_ = Converter.shared.candidates(for: "もなか", leftContext: "")
application.run()
