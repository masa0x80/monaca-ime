# monaca-ime

自分用の macOS 向け日本語 IME。かな漢字変換には [AzooKeyKanaKanjiConverter](https://github.com/azooKey/AzooKeyKanaKanjiConverter) を使う。学習、ユーザー辞書、予測変換はまだない。

## 必要なもの

- macOS 26 以降
- Swift 6.2 以降（Xcode）

## 使い方

```sh
make test       # テスト
make install    # ビルドして ~/Library/Input Methods に入れる
make uninstall  # 取り除く
```

初回は「システム設定 → キーボード → 入力ソース → 編集」で、日本語の「Monaca」を追加する。
一覧に出ないときは、ログアウトしてログインし直す。

## キー操作

| キー | 入力中 | 候補選択中 |
|---|---|---|
| Space | 変換 | 次の候補 |
| ↓ / ↑ | 何もしない | 次 / 前の候補 |
| 1〜9 | 数字を入力 | その番号の候補を確定 |
| Enter | かなのまま確定 | 選択中の候補を確定 |
| Backspace | 1 文字削除 | 読みに戻る |
| Esc | 取り消し | 読みに戻る |
| 文字キー | 入力を続ける | 表示どおりに確定し、次の入力を始める |
| Command / Control / Option + キー | 確定してからアプリに渡す | 同左 |

読みの一部だけの候補を確定すると、残りを続けて変換する。

`nn` で「ん」になる。「こんな」は `konnna` と打つ。

## 構成

- `Sources/MonacaCore`: ローマ字変換と状態遷移。AppKit に依存しない
- `Sources/MonacaConversion`: 変換エンジンとの接続
- `Sources/MonacaIME`: InputMethodKit との接続と候補ウィンドウ
- `Resources`: Info.plist とアイコン

IME をブレークポイントで止めるとデスクトップごと固まることがあるため、ロジックは `MonacaCore` に置いてテストで確認する。

## ライセンス

このリポジトリーのソースコードは [MIT License](LICENSE)。

ビルド時に取得してアプリに同梱するものには、それぞれのライセンスが適用される。

- AzooKeyKanaKanjiConverter: MIT License
- azooKey の辞書: Apache License 2.0
- zenz-v3.2-small: CC BY-SA 4.0
