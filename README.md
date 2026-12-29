# monaca-ime

自分用の macOS 向け日本語 IME。かな漢字変換には [AzooKeyKanaKanjiConverter](https://github.com/azooKey/AzooKeyKanaKanjiConverter) と、ニューラルモデル [zenz-v3.2-small](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf)（CC BY-SA 4.0）を使う。予測変換はまだない。

## 必要なもの

- macOS 26 以降
- Swift 6.2 以降（Xcode）

## 使い方

```sh
make test       # テスト
make install    # （初回は約 74MB のモデルを取得し）ビルドして ~/Library/Input Methods に入れる
make uninstall  # 取り除く
```

初回は「システム設定 → キーボード → 入力ソース → 編集」で、日本語の「Monaca」を追加する。
一覧に出ないときは、ログアウトしてログインし直す。

## キー操作

| キー | 入力中 | 候補選択中 |
|---|---|---|
| Space | 変換 | 次の候補 |
| ↓ / ↑ | 何もしない | 次 / 前の候補 |
| Shift + → / Ctrl + o | 何もしない | 変換範囲を 1 文字伸ばす |
| Shift + ← / Ctrl + i | 何もしない | 変換範囲を縮める（最初は先頭の文節まで、以降は 1 文字ずつ） |
| Ctrl + j | ひらがなにする | 同左 |
| Ctrl + k | カタカナにする | 同左 |
| Ctrl + l | 全角英数にする | 同左 |
| Ctrl + ; | 半角英数にする | 表示がカタカナなら半角カタカナ、それ以外は半角英数にする |
| 1〜9 | 数字を入力 | その番号の候補を確定 |
| Enter | 表示どおりに確定 | 選択中の候補を確定 |
| Backspace | 1 文字削除 | 読みに戻る |
| Esc | ライブ変換を読みに戻す。読みなら取り消し | 読みに戻る |
| 文字キー | 入力を続ける | 表示どおりに確定し、次の入力を始める |
| そのほかの Command / Control / Option + キー | 確定してからアプリに渡す | 同左 |

Ctrl + j / k / l / ; は、候補選択中は変換範囲だけに効く。続けて押すと切り替わり、Space を押すと普通の変換に戻る。
半角カタカナにするには、Ctrl + k、Ctrl + ; の順に押す。直接変換した結果は学習しない。

読みの一部だけの候補を確定すると、残りを続けて変換する。

`nn` で「ん」になる。「こんな」は `konnna` と打つ。

## ライブ変換

打鍵が 50ms 途切れるたびに、そこまでの読みを変換して表示する。Space を押さずに Enter で確定できる。

- Space を押すと、これまでどおり候補を選べる
- Esc を押すと読みに戻り、確定するか取り消すまでライブ変換を止める
- 読みが 1 文字だけのときは変換しない
- 入力メニューの「ライブ変換」でオン・オフを切り替える

変換は 1 回あたり 40〜60ms（M1、30 文字までの文で 1 文字ずつ打って実測、最大 65ms）。

## ユーザー辞書

入力メニューの「ユーザー辞書を開く」で `~/Library/Application Support/Monaca/dictionary.tsv` を開き、読みと単語をタブで区切って 1 行ずつ書く。保存すると、次の変換から使われる。

```
もなか	Monaca
```

この Mac だけで使う単語は、`~/.local/share/monaca-ime/dictionary.tsv`（ローカル辞書）に同じ形式で書ける。入力メニューの「ローカル辞書を開く」で開く。2 つの辞書は両方使われ、同じ読みではローカル辞書の単語が先に出る。

- `#` で始まる行と、3 列目以降は無視する。Google 日本語入力や Mozc から書き出した辞書も使える
- 読みが完全に一致すれば候補の先頭に出る。ただし、前回選んだ候補があればそちらが優先される
- 別の場所にあるファイルへのシンボリックリンクにもできる
- 一度確定した単語は学習にも残るため、辞書から消しても候補に出ることがある

## 学習

変換して確定した候補を覚え、次から上に出やすくする。候補を選ばずに Enter で確定した文字は、ライブ変換の結果も含めて覚えない。

データは `~/Library/Application Support/Monaca/Learning` に、暗号化せずに保存する。外部には送らない。
消すときは、入力メニューの「学習をリセット…」を選ぶ。`make uninstall` では消えない。

## 変換精度

AJIMEE-Bench（JWTD_v2/v1、200 問）で、第 1 候補が正解した数。M1、メモリ 8GB での実測。

| 設定 | 正解 | 時間の中央値 | 時間の 95% 点 | 最大メモリ |
|---|---:|---:|---:|---:|
| 辞書だけ | 75 | 10ms | 40ms | 71MB |
| zenz-v3.2-xsmall、推論上限 10 | 118 | 44ms | 199ms | 153MB |
| **zenz-v3.2-small、推論上限 5（採用）** | 140 | 61ms | 259ms | 214MB |
| zenz-v3.2-small、推論上限 10 | 141 | 60ms | 280ms | 215MB |

zenz には、カーソルの直前の文字（同じ行の最大 40 文字）も渡す。処理はすべて端末内で行う。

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
