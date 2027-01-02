# ReversiElixir

[![CI](https://github.com/yuta-yoshinaga/reversielixir/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/yuta-yoshinaga/reversielixir/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/yuta-yoshinaga/reversielixir)](https://github.com/yuta-yoshinaga/reversielixir/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

ブラウザで遊べるリバーシです。ルールの判定と CPU の思考は、Elixir で書いたサーバーが行います。

**[遊んでみる](https://reversielixir.onrender.com/)**（インストールなしで CPU 対戦や二人対戦を始められます。しばらくアクセスがないとサーバーが止まるため、最初の表示に時間がかかることがあります。サーバーが止まっても、同じブラウザなら続きから遊べます）

<img src="docs/images/board.png" alt="対局中の画面" width="480">

## できること

- CPU との対戦（弱い・普通・やや強い・強い、先手か後手を選択）と、1 台での二人対戦
- 6×6 から 16×16 までの盤
- 置ける場所と、裏返せる石の数の表示（アシストモード）
- 直前に置かれた石の印と、CPU の強さごとの戦績（最後まで打った対局だけを数えます）
- 待った（1 手戻す。CPU との対局では自分の番まで戻ります。使った対局は戦績に数えません）
- 棋譜の表示
- ゲームの速さの変更と、終了アニメーションの切り替え
- キーボードでの操作。盤の上では矢印キーで動き、Enter で石を置きます
- 石、マス、枠線の色と、17 種類のテーマの変更
- 対局の再開。同じブラウザならページを再読み込みしても続きから遊べます

設定と戦績はブラウザに保存されます。アシストモード、ゲームスピード、ゲーム終了アニメ、テーマ、色は、対局を続けたまま変えられます。ほかの設定を変えると、確認のあとで新しい対局が始まります。

## 動かし方

### Elixir で動かす

Elixir 1.19 と OTP 28 以降が必要です。依存を取得して、リポジトリ直下からサーバーを起動します。

```sh
mix deps.get
PORT=8080 mix run --no-halt
```

<http://localhost:8080/> を開きます。`public/` を読み込むため、リポジトリの直下で実行してください。

### Docker で動かす

```sh
docker build -t reversielixir .
docker run --rm -p 8080:8080 reversielixir
```

## 仕組み

ブラウザは、押されたマスの座標をサーバーに送ります。サーバーは石を置けるかを判定し、CPU の手まで進めて、描画の指示を JSON で返します。対局は 1 局ごとに 1 つのプロセスがメモリ上に持ち、最後の利用から 24 時間で期限切れになり、最大 10,000 件まで保持します。対局が失われたときは、Cookie から作り直します。

サーバーは次のように構成しています。

| 場所 | 役割 |
|---|---|
| `lib/reversi_elixir/domain/` | リバーシのルール、CPU、対局 |
| `lib/reversi_elixir/usecase/` | 対局操作のユースケース |
| `lib/reversi_elixir/adapter/` | リクエストの解釈と JSON |
| `lib/reversi_elixir/web/` | HTTP、セッション、Cookie、静的ファイル |
| `lib/reversi_elixir/application.ex` | 起動処理 |
| `public/` | 画面（HTML、CSS、JavaScript） |

画面の `public/` は reversigo v2.0.0 の複製です。違いは `index.html` の起動行と `og:image` のホストの 2 か所です。`scripts/shared-page.sh check` で確かめられます。

### 正解の記録

`test/golden/` には v1.9.3 で記録した 102 局を収録しています。v2.0.0 のサーバー部分は v1.9.3 と同一です。`test/golden_test.exs` で応答と Cookie を照合します。

コードの説明は [API ドキュメント](https://yuta-yoshinaga.github.io/reversielixir/) で読めます。`develop` にマージするたびに更新されます。

### Go 版との違い

- セッションの保存先はファイルではなくメモリです。
- 古い形式 1 の Cookie は読み込みません。
- `/version` が返すコミットは、ビルド時の情報ではなく環境変数 `RENDER_GIT_COMMIT` から読みます。
- 接続の時間制限は読み込みの 30 秒だけです（Go 版は、ヘッダー、書き込み、待機にも制限があります）。停止時は、処理中の要求を最大 8 秒待ちます。
- `para` の検査では項目名の大文字と小文字を区別し、値が `null` の項目は受け付けません。

## ほかの版

同じリバーシを、ほかの言語でも作っています。

[Go](https://github.com/yuta-yoshinaga/reversigo) ／ [Rust](https://github.com/yuta-yoshinaga/reversirust) ／ [Zig](https://github.com/yuta-yoshinaga/reversizig) ／ [Kotlin](https://github.com/yuta-yoshinaga/reversikotlin) ／ [Swift](https://github.com/yuta-yoshinaga/reversiswift) ／ [Haskell](https://github.com/yuta-yoshinaga/reversihaskell) ／ [Ruby](https://github.com/yuta-yoshinaga/reversiruby) ／ [PHP](https://github.com/yuta-yoshinaga/reversiphp) ／ [Python](https://github.com/yuta-yoshinaga/ReversiPython) ／ [Java](https://github.com/yuta-yoshinaga/reversijava) ／ [Java（Spring Boot）](https://github.com/yuta-yoshinaga/reversispring) ／ [Node.js](https://github.com/yuta-yoshinaga/reversinodejs) ／ [ASP.NET Core](https://github.com/yuta-yoshinaga/ReversiAspDotNetCore) ／ [C](https://github.com/yuta-yoshinaga/reversic) ／ [C++](https://github.com/yuta-yoshinaga/reversicplusplus) ／ [D](https://github.com/yuta-yoshinaga/reversid) ／ [Objective-C](https://github.com/yuta-yoshinaga/reversiobjectivec) ／ [COBOL](https://github.com/yuta-yoshinaga/reversicobol)

黒、白、青、赤の 4 色で遊ぶ版もあります。

[4 色の Java](https://github.com/yuta-yoshinaga/reversi4colorjava) ／ [4 色の PHP](https://github.com/yuta-yoshinaga/reversi4colorphp)

PC に入れて遊ぶアプリもあります。

2 色: [Electron（Windows・Mac・Linux）](https://github.com/yuta-yoshinaga/electron_reversi) ／ [WPF（Windows）](https://github.com/yuta-yoshinaga/reversiwpf) ／ [Windows Forms（Windows）](https://github.com/yuta-yoshinaga/reversiform)

4 色: [Electron（Windows・Mac・Linux）](https://github.com/yuta-yoshinaga/electron_reversi4color) ／ [WPF（Windows）](https://github.com/yuta-yoshinaga/reversi4colorwpf) ／ [Windows Forms（Windows）](https://github.com/yuta-yoshinaga/reversi4colorform)

## 開発

| コマンド | 内容 |
|---|---|
| `./.claude/receipt-check.sh` | 整形、コンパイル、試験 |
| `./.claude/receipt-check.sh quick` | 整形とコンパイル |
| `scripts/shared-page.sh check` | 共通画面の複製を確認 |
| `scripts/smoke-image.sh reversielixir` | Docker イメージを確認 |
| `scripts/api-docs.sh` | API ドキュメントを `_site/` に生成 |

ほかのコマンドと開発の決まりは [CLAUDE.md](CLAUDE.md) にあります。変更は `develop` 向けの Pull Request で送ってください。

`master` にマージすると[本番環境](https://reversielixir.onrender.com/)に反映され、[Release](https://github.com/yuta-yoshinaga/reversielixir/releases) も作られます。

## コントリビューション

コントリビューション歓迎です！手順は [CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。

1. Fork する
2. `develop` からブランチを作る (`git switch -c feat/amazing-feature`)
3. コミットする (`git commit -m 'feat: add amazing feature'`)
4. push する (`git push origin feat/amazing-feature`)
5. `develop` へ Pull Request を送る

## ライセンス

[MIT](LICENSE)
