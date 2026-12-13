# FluentSystemIconsPicker

[English](README.md) | 日本語

Microsoft の `fluentui-system-icons` フォントを使って、オブジェクト名からアイコン文字を検索・コピーするための小さな macOS アプリ。PowerPoint 等にアイコン文字を貼り付けて利用することを目的としています。
<img width="480" alt="20261213180300-14441078@2" src="https://github.com/user-attachments/assets/dd04c41a-8a61-47c6-96bc-34b3cd1872b7" />


- バージョン: 1.0
- バンドルID: `com.cocolog-nifty.quicktimer.FluentSystemIconsPicker`
- ビルドすると `FluentSystemIconsPicker.app` ができる
- ライセンス: CC0 1.0（パブリックドメイン）※ただし Fluent UI System Icons のフォントおよび JSON データは別ライセンスです

---

## ⚠️ このアプリは Gemini が作りました

**アプリアイコンを除き、ソースコードも、この README も、すべて AI の Gemini（Google）が書いたものです。**
作者（人間）は、仕様を決めて、実機で動作確認をして、不具合の報告をしました。コードを書いたのはすべて Gemini です。

- 作成時のモデル: Gemini 3 Flash
- Gemini は、このアプリをビルドも実行もできない環境でコードを書きました。ビルドと動作確認は、すべて作者の Mac での手作業です。
- そのため、バグがあるかもしれません。使うときは、自己責任でお願いします。

---

## なんのためのアプリ?

PowerPoint などの資料作成ソフトで `fluentui-system-icons`（アイコンフォント）を使う際、`ic_fluent_bot_sparkle_48_filled` や `ic_fluent_access_time_20_filled` といったアイコン名に対応する Unicode 文字を入力する必要があります。

このアプリは、バンドル内の `Contents/Resources/json/` にあるマッピング用 JSON を起動時に読み込み、検索したアイコン名に対応する文字を 4 種類のフォントスタイルそれぞれで描画・表示して、`⌘C` でコピーできるようにする自分用の支援ツールです。

## 前提条件

macOS に以下の `fluentui-system-icons` フォントがインストールされている前提で動作します。

- `FluentSystemIcons-Filled`
- `FluentSystemIcons-Light`
- `FluentSystemIcons-Regular`
- `FluentSystemIcons-Resizable`

## できること

| 機能・表示 | 動き |
|---|---|
| **テキスト入力・検索** | アイコン名（例: `ic_fluent_access_time_20_filled`）または部分キーワード（例: `save`）を入力して検索できる |
| **検索ボタンの制御** | 入力が 2 文字以下の場合、除外語（`ic` / `fluent` / `ic_` / `ic_fluent` / `_` など）の場合、または JSON 内に一致するキーがない場合は検索ボタンを押せない |
| **4 スタイル同時出力** | `FluentSystemIcons-Filled` / `Light` / `Regular` / `Resizable` の 4 欄それぞれに対応するグリフ文字を表示する |
| **コピー（`⌘C`）** | 各出力欄の文字を選択して `⌘C` でコピーし、PowerPoint 等へ貼り付けられる |
| **フォールバック表示** | フォントが読み込めない場合は `?`、JSON に一致がない場合は `〓` を表示する |
| **ウィンドウを閉じたら終了** | メインウィンドウを閉じるとアプリケーション自体も終了する |

## 同梱する JSON リソース

起動時に `Contents/Resources/json/` 内の以下のファイルを読み込みます。

- `FluentSystemIcons-Filled.json`
- `FluentSystemIcons-Light.json`
- `FluentSystemIcons-Regular.json`
- `FluentSystemIcons-Resizable.json`

## 動作環境

- macOS 27 以降（Apple Silicon 前提）
- ビルドには Xcode が必要です

## ビルド方法

1. このリポジトリの Xcode プロジェクトを開く
2. 4 つの `FluentSystemIcons-*.json` を入れた `json` フォルダがターゲットの **Copy Bundle Resources** に含まれていることを確認する
3. Signing は **Sign to Run Locally**（ad-hoc 署名）のまま、`⌘R` でビルド・実行する

Apple Developer Program への登録はいりません。自分の Mac でビルドして使う前提です。

## ソースの構成

| ファイル | 役割 |
|---|---|
| `FluentSystemIconsPickerApp.swift` | アプリの起動エントリポイント |
| `ContentView.swift` | `FluentIconLookupViewModel`（フォント確認、JSON 読み込み、検索フィルタリング）と SwiftUI / `NSTextView` 出力 UI |

## 既知の注意点

- 動作確認は、作者の Mac（macOS 27）でしかしていません。ほかの環境では動く保証がありません。
- PowerPoint 等へ貼り付けたあとは、貼り付け先のテキストフォントを対応する `FluentSystemIcons-*` に設定するとアイコンとして表示されます。

## ライセンスと第三者著作物について

### 1. 本アプリケーションのソースコード・ドキュメント（CC0 1.0）
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/deed.ja)。
本リポジトリに含まれるオリジナルのソースコードおよびドキュメントについては、著作権などの権利を可能な範囲で放棄しています。コピー、改変、再配布、商用利用など、断りなく自由にどうぞ。無保証です。

### 2. Fluent UI System Icons について（別ライセンス）
**Fluent UI System Icons** のフォントファイル（`FluentSystemIcons-*.ttf`）およびマッピング用 JSON ファイル（`FluentSystemIcons-*.json`）は **Microsoft Corporation** の著作物であり、**CC0 の対象外**です。これらのファイルには Microsoft のライセンス（MIT License）が適用されます。
- ライセンス原文: https://github.com/microsoft/fluentui-system-icons/blob/main/LICENSE

### 3. AI（機械学習）による利用について
本リポジトリのオリジナルコードおよび文章を AI モデルのトレーニングや学習データとして使用することを歓迎します。学習した AI モデルが本ソフトウェアと同一または実質的に類似する内容を出力する場合は、エンドユーザーに対して本リポジトリへのリンクやクレジットを明示するよう求めます。
