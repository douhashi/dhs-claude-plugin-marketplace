# Issue 本文・コメントのフォーマット

spira が GitHub Issue に書き込む本文・コメントは、書式と記述量が制約される。その仕組みを定義する。

## 原則

- Issue は読み手（implementer・レビュアー）が短時間で把握できる量に収める
- 書式と上限の定義はテンプレートファイルが単一ソースであり、スキル・エージェントの本文には書かない
- 差分で足りるコメントは差分だけを書く
- 上限は投稿前に機械的に検証する
- 受け入れ基準は自動テスト（`mise run check` / CI）で担保できる文に限り、人が確かめることは任意の節 `## 人手によるテスト項目` に分ける。時間待ち・感覚の基準は書き換えてどちらかに振り分ける。決まりと書き換え例の正本は `spira/templates/issue-body.md` の「受け入れ基準の書き方」節

## テンプレート

`spira/templates/` 配下の markdown ファイルが書式と上限を定義する。

| ファイル | 定義対象 | 上限 |
|:--|:--|--:|
| `_rules.md` | 共通ルール・上限一覧・投稿手順 | — |
| `issue-body.md` | Issue 本文 | 1,500 字 |
| `implementation-plan.md` | `## 実装計画` | 2,500 字 |
| `plan-revision.md` | `## 計画の修正` | 500 字 |
| `design-decision.md` | `## 設計判断` | 800 字／論点 |
| `implementation-result.md` | `## 実装内容` | 1,200 字 |
| `implementation-result.md`（差分版） | `## 設計判断に基づく修正` / `## CI 修正 (N回目)` / `## 既定ブランチへの追従 (M回目)` | 500 字 |
| `qa-result.md` | `## QA 結果` / `## CI 失敗 (N回目)` | 300 字 |
| `completion-report.md` | `## PR 作成` / `## 完了報告` / `## CI 修正打ち切り` / エスカレーション Issue 本文 | 200 / 500 / 300 / 500 字 |
| `blocked.md` | `## 人手対応待ち` | 300 字 |
| `verification.md` | `## 受け入れ検証`（元 Issue） / `## 受け入れ検証`（人手検証 Issue へのコメント） / NG の Issue 本文 | 500 / 300 / 1,500 字 |

上限一覧の正本は `spira/templates/_rules.md`。本表は概要であり、値を変える場合は
`_rules.md` と該当テンプレートの両方を更新する。

## 起票前の承認

Issue の起票は取り消しにくいため、create-issue スキルは本文を書く前に
**作成予定 Issue の一覧表**を提示して承認を得る。書式は
`spira/skills/create-issue/templates/issue-plan.md`（`#` / タイトル / 目的 / 完了条件 / 依存）。

Issue どうしの依存（先に完了していないと着手できない関係）は本文に書かず、起票時に GitHub の Blocked by で設定する。
依存は同時に起票する Issue どうしだけでなく、既存の Open Issue とも照合する（逆向きの依存は既存の Issue 側に付ける）。
書き方は `issue-plan.md` の「依存の書き方」節が単一ソース。
同じ回に起票する Issue を本文で参照するときは表の番号などの仮番号を残さず、起票後に実番号 `#N` へ置き換える（記述ルールは `spira/templates/issue-body.md`、置き換えの手順は `spira/skills/create-issue/SKILL.md` が単一ソース）。

起票の対象は、完了したときにコードベースの状態が変わる Issue に限る。判定基準と、
外した項目を brainstorming に回す書式も `issue-plan.md`（「起票の可否」「起票しない項目の扱い」節）が単一ソース。

Issue のタイトルは Conventional Commits スタイル（`<type>(<scope>): <説明>`）で書く。
`type` と使い分けの定義も `issue-plan.md` が単一ソースであり、スキル本文には書かない。

implement / do が CI 修正打ち切り時に起票するエスカレーション Issue も同じ書式に従う。
こちらのタイトルは `spira/templates/completion-report.md` の「エスカレーション Issue のタイトル」節が
単一ソースで、`fix(<scope>): #<元 Issue 番号> の CI 失敗を解消する` に固定する（既定ブランチへの追従の上限・マージ不可で打ち切ったときも同じ）。

`## 実装計画` の検証必須事項の検証担当は `implementer`（手元で完結）/ `qa`（CI）/ `verify`（共有の実機・テスト環境が要る）/ `人手（<分類>）` から選ぶ。
`人手` の分類は `元に戻せない操作が要る` / `届かない他社サービス` の 2 つだけで、正本は `spira/skills/verify/sets/means.md`（書式は `spira/templates/implementation-plan.md`）。
`## 実装内容` の検証結果の値は `OK` / `要verify` / `要人手（<分類>）` である。

`verify` / `人手` の検証担当は、Issue 本文の `## 人手によるテスト項目` の行からだけ起こす（節の無い Issue は、自動テストで担保できない受け入れ基準の行を読み替える）。

implement / do は、`## 実装内容` の検証結果に `要verify` か `要人手` の行があっても止まらずにマージまで進め、
人手検証 Issue は起票しない。どちらかの行が 1 行でもあれば、`## 完了報告` に `- 人手によるテスト項目:` で始まる行（`要verify`・`要人手` の件数と `## 実装内容` への参照付き）を残す（行頭は固定文言。書式は `spira/templates/completion-report.md` の `## 完了報告` 節が単一ソース）。
項目は元 Issue の人手によるテスト項目に残り、`spira:verify` が確かめる。
値が入るまで実装・テストが進まないもの（シークレット未設定など）は、従来どおり `## 人手対応待ち`（`blocked.md`）で止まる。

- 承認前に `gh issue create` を実行しない
- 承認段階で本文の全文は提示しない。ユーザーが求めた Issue の分だけ `issue-body.md` に沿って提示する
- 承認は表全体に対して行う。承認されたら全行を起票し、行を選んで一部だけ起票しない
- 粒度・分割・統合などの調整が入ったら、表を作り直して再提示し、改めて承認を得る

verify は、複数の Issue の `要verify` / `要人手` の行と、入力された既存の人手検証 Issue の受け入れ基準を、テスト環境（無ければ手元）でユーザーと同じ経路の手段（ブラウザ・adb・tmux・curl など。原則と例は `spira/skills/verify/sets/means.md`）を使ってまとめて確かめ、各項目を `OK` / `NG` / `未実施` に振り分ける。
autopilot から呼べるよう、承認を待たずに `gh issue create` で直接起票する（起票するのは NG の Issue だけで、人手検証 Issue は起票しない）。
OK と未実施の項目は元 Issue に `## 受け入れ検証` コメントで記録し、NG の項目は `fix(<scope>): #<元 Issue 番号> の受け入れ基準を満たす`（ラベルなし）を項目ごとに起票する。
未実施の理由は `元に戻せない操作が要る` / `届かない他社サービス`（試さない理由としてだけ使う）・`テスト環境なし`・つまずきの事実のいずれかにする。テスト環境が無いことだけを理由に試すのをやめない。
入力した既存の人手検証 Issue には行き先をコメントし、本文は編集しない。未実施が残れば閉じず、0 件なら閉じる。
NG の Issue のタイトルに `#N の CI 失敗` を含めない。タイトル・本文・コメントの書式は `spira/templates/verification.md` が単一ソース。

## 参照方法

`${CLAUDE_PLUGIN_ROOT}` は skill と agent の本文いずれでも、出現箇所を問わず展開される
（[plugins-reference](https://code.claude.com/docs/ja/plugins-reference.md) の環境変数の節）。
スキル・エージェントは次の形でテンプレートを指し、Claude に Read させる。

```markdown
`${CLAUDE_PLUGIN_ROOT}/templates/implementation-plan.md` を Read し、その雛形どおりに記述する
```

SKILL.md で `@path` によるインポートは使えない（`@` は CLAUDE.md の機能）。
プラグイン内の共有ファイルは上記の `${CLAUDE_PLUGIN_ROOT}` で、スキル固有の補助ファイルは
相対 markdown リンクで参照する。

## 誰がテンプレートを読むか

| 書き込み先 | 書き手 | テンプレートを読む主体 |
|:--|:--|:--|
| `## 実装計画` / `## 計画の修正` | planner | エージェント自身 |
| `## 設計判断` | po | エージェント自身 |
| `## 実装内容` / `## 設計判断に基づく修正` / `## CI 修正 (N回目)` / `## 既定ブランチへの追従 (M回目)` | implementer / setup | エージェント自身 |
| `## QA 結果` / `## CI 失敗 (N回目)` | qa | エージェント自身 |
| Issue 本文 | create-issue スキル | スキル自身 |
| `## PR 作成` / `## 完了報告` / `## CI 修正打ち切り` / エスカレーション Issue 本文 | implement / do スキル | スキル自身 |
| `## 受け入れ検証` / NG の Issue 本文 | verify スキル | スキル自身 |
| `## 人手対応待ち` | setup / autopilot のライン（サブエージェントまたは T3 Code のスレッド） | setup はエージェント自身、ラインはライン自身（`context.md` の「ライン規約」から参照） |

オーケストレータがエージェントに渡すのは**見出しだけ**でよい。テンプレートの解決はエージェントが行う。

## 上限の担保

字数の自己申告は当てにならないため、投稿前に `wc -m` で確認する。

```bash
mkdir -p .tmp
cat > .tmp/spira-comment-<Issue 番号>.md <<'EOF'
（本文）
EOF

wc -m .tmp/spira-comment-<Issue 番号>.md          # 上限以内であることを確認する
gh issue comment <ISSUE_URL> --body-file .tmp/spira-comment-<Issue 番号>.md
```

`--body-file` を使うのは、投稿前に `wc -m` を挟むためである。
一時ファイル名に Issue 番号を付けるのは、並行して走る autopilot のラインどうしで同じファイルを上書きし合わないためである（命名は `_rules.md` の「投稿手順」が正本）。
上限を超えた本文は投稿しない。`_rules.md` の優先順位に従って削り、再度確認する。

## 差分で記録するコメント

以下は差分のみを記録し、参照元コメントの内容を再掲しない。

| コメント | 内容 | 参照元 |
|:--|:--|:--|
| `## 計画の修正` | 論点 / 決定 / 計画への反映 の表 | `## 実装計画` |
| `## 設計判断に基づく修正` | 修正したファイルと修正内容の表 | `## 実装内容` |
| `## CI 修正 (N回目)` | 修正したファイルと修正内容の表 | `## 実装内容` |
| `## 既定ブランチへの追従 (M回目)` | 解消したファイルと両立のさせ方の表 | `## 実装内容` |
| `## 完了報告` | PR URL・マージ結果・変更ファイル数 | `## 実装内容` と PR の diff |
