# Chashaku（茶杓）— 自分用 Claude Code 使用量モニタ

Claude Code をどれだけ、何に使ったかを落ち着いて見るための macOS アプリです。Temae（点前）や Sumidemae（炭手前）と同じ茶室の道具として並びます。

## 名前とアイコン

茶杓は、抹茶をすくってはかる竹のさじです。使った量をはかるアプリなので、この名前にしました。

アイコンは、抹茶の山に置いた茶杓です。ほかのアプリと同じ生成りのタイルに `scripts/make_icon.swift` で描いています。

```sh
swift scripts/make_icon.swift
```

## 画面

| 場所 | 内容 |
|---|---|
| 上の帯 | 5時間枠と週枠の残り、今日の出力トークン。残りは棗（抹茶入れ）の中身で示す |
| 概要 | 日別の出力トークンと、モデルごとの内訳 |
| プロジェクト | Git リポジトリごとの使用量。worktree は元のリポジトリに含める |
| ツール | Claude が使ったツールの回数 |
| セッション | セッションごとの使用量と、作った PR。サブエージェントの分も含む |

API の従量課金や Bedrock、Vertex のように枠のない契約では、枠の代わりに 7 日間と今月の使用量を出します。

期間は「今日」「7日間」「30日間」「全期間」から選べます。1 分ごとに更新します。「キャッシュ」は、キャッシュの読み込みと書き込みの合計です。

## 仕組み

トークンは、この Mac にある Claude Code のログから数えます（1 分ごと）。枠の残りは、`claude` コマンドの `/usage` から取ります（5 分ごと）。`/usage` はトークンを使いません。Chashaku がログイン情報に触れることはなく、通信は `claude` コマンドに任せます。

| もと | 使いみち |
|---|---|
| `~/.claude/projects/**/*.jsonl` | トークン、ツール、セッション、PR |
| `claude -p /usage` | 枠の残りとリセット時刻 |
| `claude auth status` | プランの種類（名前やメールアドレスは使わない） |
| `~/Library/Application Support/Claude/plan-usage-history.json` | 枠の残り（`/usage` が使えないときの代わり） |

集計した数字は `~/Library/Application Support/dev.ikeyu.chashaku/history.json` に保存します。Claude Code のログはしばらくすると消えますが、一度数えた分はここに残ります。会話の本文とタイトルは保存しません。プロジェクトのパスと PR の番号は保存します。

## 注意

- ログも `/usage` の文章も、公式に形式が決まったものではないので、Claude の更新で読めなくなることがあります。
- 枠の残りが 10 分以上更新できないときは、いつの値かを添えます。リセットを過ぎた値や、枠の長さより古い値は「—」にします。
- 動作を確かめたのは Pro だけです。Max、Team、Enterprise、API、Bedrock、Vertex は、公式の説明をもとに作っています。支出の上限（金額）には対応していません。
- Bedrock や Vertex をシェルの環境変数で設定していると、Dock から開いた Chashaku には見分けられません。`~/.claude/settings.json` の `env` に書けば見分けられます。
- claude.ai のチャットと、ほかの Mac で使った分のトークンは数えられません。
- ログには同じ応答が複数行に分かれて入っています。重複して数えないよう、応答の ID でまとめています。

## 必要なもの

- Flutter
- Xcode

## 開発

```sh
flutter run -d macos     # 起動
flutter test             # テスト
flutter build macos      # リリースビルド
```
