---
name: do
description: "GitHub Issue に基づいて計画から PR マージまでを一気通貫で自律実行する。do, やって, 進めて"
argument-hint: "<Issue URL> [--defer-manual]"
user-invocable: true
---

GitHub Issue ISSUE_URL について、計画 → 実装 → PR 作成 → CI 監視・マージまでを単一フローで実行してください。
`planned` ラベルが既に付いている場合は計画フェーズをスキップします。

## Philosophy

- **記録の徹底**: 全ての判断と結果を Issue に記録する
- **手順の遵守**: 定められた Phase を順序通り遂行する

## Role

あなたは**開発サイクル全体を制御するオーケストレーター**です。エージェントを起動し、結果を Issue に記録させてください。

## 入力の解析

引数（`$ARGUMENTS`）から以下の変数を抽出してください。`--defer-manual` は Issue URL の前後どちらに置いてもよい。

```
# 例: https://github.com/octocat/hello-world/issues/42 --defer-manual
DEFER_MANUAL=false
for ARG in $ARGUMENTS; do
  case "$ARG" in
    --defer-manual) DEFER_MANUAL=true ;;
    *) ISSUE_URL="$ARG" ;;
  esac
done
OWNER=$(echo "$ISSUE_URL" | sed -E 's|.*/([^/]+)/[^/]+/issues/[0-9]+$|\1|')
REPOSITORY=$(echo "$ISSUE_URL" | sed -E 's|.*/([^/]+)/issues/[0-9]+$|\1|')
ISSUE_NO=$(echo "$ISSUE_URL" | grep -oE '[0-9]+$')
```

| 変数 | 用途 |
|:--|:--|
| `ISSUE_URL` | `gh issue view` / `gh issue comment` など GitHub CLI コマンドの識別子 |
| `OWNER` | リポジトリオーナー |
| `REPOSITORY` | リポジトリ名 |
| `ISSUE_NO` | ブランチ名・コミットメッセージ・PR タイトルなど番号が必要な箇所 |
| `DEFER_MANUAL` | `true` なら Phase 5 で人手検証 Issue を起票せず、`## 完了報告` に後回しの行を書く（既定 `false`） |

## 共通オペレーション

### Issue の取得

Bash ツールで Issue の内容を取得する。**コマンドは必ず分けて実行すること。**

1. `gh issue view ISSUE_URL`
2. `gh issue view ISSUE_URL --comments`

### テンプレートの参照

Issue に書き込む全てのコメントは、書式と記述量の上限がテンプレートファイルで定義されている。
オーケストレータが直接記録するコメントは、**書く前に該当テンプレートを Read すること。**

| 出力 | テンプレート |
|:--|:--|
| `## PR 作成` / `## 完了報告` / `## CI 修正打ち切り` / エスカレーション Issue / 人手検証 Issue | `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` |
| コミットメッセージ / PR タイトル / PR 本文 | `${CLAUDE_PLUGIN_ROOT}/templates/commit-and-pr.md` |

共通ルール `${CLAUDE_PLUGIN_ROOT}/templates/_rules.md` も併せて読むこと。
エージェントが記録するコメント（`## 実装計画`・`## 設計判断`・`## 実装内容`・`## QA 結果` 等）のテンプレートは
各エージェントが自身で参照するため、オーケストレータは**見出しだけを渡せばよい**。

投稿前に必ず `wc -m` で字数を確認し、上限を超えていれば削ってから投稿する。

```
mkdir -p .tmp
cat > .tmp/spira-comment-ISSUE_NO.md <<'EOF'
（テンプレートに沿った本文）
EOF

wc -m .tmp/spira-comment-ISSUE_NO.md
gh issue comment ISSUE_URL --body-file .tmp/spira-comment-ISSUE_NO.md
```

### Issue へのコメント記録

各 Phase の結果は、起動した **エージェント自身** が `gh issue comment` で記録する。
オーケストレータはエージェントへのプロンプトに以下を必ず含めること。

- `ISSUE_URL`
- そのフェーズで使用する見出し

エージェントが記録した旨の応答を受け取ったら、サマリのみをユーザーに提示する（再度 `gh issue comment` を打つ必要はない）。

ただし以下のオーケストレータ自身が直接 Issue に書き込むコメントは例外として、Bash ツールで `gh issue comment` を使用する。
- `## PR 作成`
- `## CI 修正打ち切り`
- `## 完了報告`

### 作業場所の決定

実装作業の前に、作業するワークツリー `WORK_DIR` とブランチ `WORK_BRANCH` を決める。
まず、起動したディレクトリがリポジトリ本体のチェックアウトか、本体以外のワークツリーかを判定する。**コマンドは必ず分けて実行すること。**

1. `git rev-parse --path-format=absolute --git-dir`
2. `git rev-parse --path-format=absolute --git-common-dir`

2 つの出力が同じなら**本体モード**、異なれば**起動元モード**とする。

**本体モード**（本体のチェックアウトで起動された場合）: ワークツリーを作成する。

```
git worktree add ../REPOSITORY-impl-ISSUE_NO -b impl-ISSUE_NO
```

`WORK_DIR` は `../REPOSITORY-impl-ISSUE_NO`、`WORK_BRANCH` は `impl-ISSUE_NO` とする。
ワークツリーのパスは `git worktree list` で確認できる。

**起動元モード**（本体以外のワークツリーで起動された場合）: `git worktree add` は実行せず、起動元のワークツリーで作業する。

1. `WORK_DIR` を `git rev-parse --show-toplevel` の出力とする
2. `WORK_BRANCH` を `git branch --show-current` の出力とする
3. 2 の出力が空（detached HEAD）なら `git switch -c impl-ISSUE_NO` を実行し、`WORK_BRANCH` を `impl-ISSUE_NO` とする

起動元モードでは、ワークツリーとブランチは起動元の持ち物なので、このスキルは削除しない。

以降の実装フェーズと CI 修正フェーズでは、`WORK_DIR` 内で作業を行う。

### planned ラベルの確保

計画完了後にラベル付与で使用する。ラベルが存在しない場合は青色（`0075ca`）で作成すること。

```
gh label list --repo OWNER/REPOSITORY --search planned --json name --jq '.[].name' | grep -x planned || \
  gh label create planned --repo OWNER/REPOSITORY --color 0075ca --description "実装計画が策定済み"
```

### escalated ラベルの確保

CI 修正打ち切り時と人手検証 Issue の起票で使用する。ラベルが存在しない場合は赤色（`d73a4a`）で作成すること。

```
gh label list --repo OWNER/REPOSITORY --search escalated --json name --jq '.[].name' | grep -x escalated || \
  gh label create escalated --repo OWNER/REPOSITORY --color d73a4a --description "人手による対応が必要"
```

### 既定ブランチへの追従

PR のブランチに既定ブランチの変更を取り込む。Phase 3 の PR 作成前と、Phase 4 で qa が `要追従` を返したときに行う。
並行して進む他の Issue の PR が先にマージされると、この PR はコンフリクトして CI が起動しなくなる（GitHub はコンフリクトのある PR でワークフローを起動しない）ため、マージ前に追いつかせる。

rebase ではなく merge で取り込む。push 済みのブランチを書き換えず force push が要らないためで、PR は squash マージするので履歴にも残らない。

1. 既定ブランチ名を取得する
   ```
   gh repo view OWNER/REPOSITORY --json defaultBranchRef --jq .defaultBranchRef.name
   ```
2. `WORK_DIR` 内で取り込む。**コマンドは必ず分けて実行すること。**
   1. `git fetch origin`
   2. `git merge --no-edit origin/DEFAULT_BRANCH`
3. 結果で分岐する

   | 結果 | 行動 |
   |:--|:--|
   | `Already up to date.` | 何もしない |
   | コンフリクトなく取り込めた | PR 作成後なら `git push` する。PR 作成前は push しない（Phase 3 で push する）。検証は CI に任せる |
   | コンフリクトした | `git merge --abort` で戻し、Phase 2 と同じエージェント（`setup` または `implementer`）に解消させる |

エージェントへのプロンプトには以下を含めること。

- `WORK_DIR` で `git fetch origin` と `git merge origin/DEFAULT_BRANCH` をやり直し、コンフリクトを解消すること
- 既定ブランチ側の変更は他の Issue で入ったものなので消さず、この Issue の変更と両立させること
- テストと静的解析を通してからマージコミットを作ること。PR 作成後なら `git push` まで行うこと
- `ISSUE_URL` と見出し `## 既定ブランチへの追従 (M回目)`（Phase 3 では `## 既定ブランチへの追従 (PR 作成前)`）を渡し、解消内容を **エージェント自身が** `gh issue comment` で記録すること

## 手順

### Phase 0: 計画策定済みチェック

Issue のラベルを取得する。

```
gh issue view ISSUE_URL --json labels --jq '.labels[].name'
```

`planned` ラベルが付与されている場合は **Phase 1 と Phase 1.5 をスキップ** し、Phase 2 から開始する。
付与されていない場合は Phase 1 から開始する。

### Phase 1: 設計（planner エージェント）

**Agent ツールを `subagent_type: "planner"` で起動**し、タスクの実装計画を作成させてください。

```
Agent ツール呼び出し:
  subagent_type: "planner"
  description: "実装計画を作成"
  prompt: （以下の内容を含める）
```

プロンプトには以下を含めてください:
- Issue の内容（タイトル・本文・コメント）
- 計画にはドキュメント更新も含めること
- 「検証必須事項」を必ず記述すること（該当がない場合のみ「なし」）
- `ISSUE_URL` と見出し `## 実装計画` を渡し、計画全文を **planner エージェント自身が** `gh issue comment` で記録すること

planner エージェントの結果を受け取ったら:
1. 計画内容のサマリをユーザーに提示する
2. 「設計判断が必要な論点」が「なし」でなければ Phase 1.5 に進む。「なし」であれば Phase 1.9 に進む

### Phase 1.5: 設計判断（PO エージェント・計画フェーズ）

planner が挙げた設計判断の論点を **すべて 1 つのプロンプトに集約** し、**Agent ツールを `subagent_type: "po"` で 1 回だけ起動**して判断を得てください。

```
Agent ツール呼び出し:
  subagent_type: "po"
  description: "設計判断を実施"
  prompt: （以下の内容を含める）
```

プロンプトには以下を含めてください:
- 全論点の内容を番号付きで列挙
- 各論点の選択肢と判断に必要な情報
- Issue の内容（背景として）
- `ISSUE_URL` と見出し `## 設計判断` を渡し、判断全文を **PO エージェント自身が** `gh issue comment` で記録すること

PO エージェントの判断を受け取ったら:
1. 判断結果のサマリをユーザーに提示する
2. 判断結果を反映した実装計画の修正が必要であれば、planner エージェントを再度起動し、見出し `## 計画の修正` で**差分のみ**を記録させる（実装計画の全文再掲は禁止。`## 実装計画` コメントはそのまま残す）
3. Phase 1.9 に進む

### Phase 1.9: planned ラベル付与

Issue に `planned` ラベルを付与する。

```
gh issue edit ISSUE_URL --add-label planned
```

### Phase 2: 実装（implementer or setup エージェント）

Issue コメントに記録されている実装計画（見出し: `## 実装計画`、および `## 計画の修正` があればその差分）を取得し、タスクの種類を判定してください。

**判定基準**:
- **環境構築タスク**: ライブラリのインストール、環境マネージャ（mise 等）の設定、フレームワークの初期化、CI の設定など、開発環境のセットアップが主目的の場合 → `setup` エージェントを使用
- **コード実装タスク**: 機能追加、バグ修正、リファクタリングなど、アプリケーションコードの変更が主目的の場合 → `implementer` エージェントを使用

判断に迷う場合（環境構築とコード実装の両方を含む等）は、主目的に応じて選択してください。

#### setup エージェントを使う場合

**Agent ツールを `subagent_type: "setup"` で起動**し、実装計画に基づいて環境を構築させてください。
**ワークツリー `WORK_DIR` 内で作業すること。**

プロンプトには以下を含めてください:
- Issue コメントから取得した実装計画の全文（`## 計画の修正` があればその差分も併せて渡す）
- 計画に忠実に環境を構築すること
- ワークツリー内で作業すること
- `ISSUE_URL` と見出し `## 実装内容` を渡し、結果を **setup エージェント自身が** `gh issue comment` で記録すること

#### implementer エージェントを使う場合

**Agent ツールを `subagent_type: "implementer"` で起動**し、実装計画に基づいてコードを実装させてください。
**ワークツリー `WORK_DIR` 内で作業すること。**

プロンプトには以下を含めてください:
- Issue コメントから取得した実装計画の全文（`## 計画の修正` があればその差分も併せて渡す）
- 計画に忠実に実装すること
- ワークツリー内で作業すること
- 計画の「検証必須事項」のうち implementer 担当項目は、すべて検証を実施し `### 検証結果` セクションに証拠とともに報告すること（証拠ファイルは `.tmp/spira-evidence/` 配下に保存）
- PR 提出前に **自己レビュー** を実施し、`### 自己レビュー` セクションに指摘があった観点のみ記載すること
- `ISSUE_URL` と見出し `## 実装内容` を渡し、結果を **implementer エージェント自身が** `gh issue comment` で記録すること

#### 共通: 結果の確認

エージェントの結果を受け取ったら:
1. 変更内容のサマリをユーザーに提示する
2. setup の返答の 1 行目が `人手対応待ち` であれば、Phase 2.5 以降（PR 作成・CI 監視・escalated 付与）に進まず、次を行って終了する
   - 本体モードでは、ワークツリーとブランチを削除する（再実行時に `git worktree add -b` が成功するようにするため）。起動元モードでは削除せずに残す。どちらのモードでも `planned` ラベルは残す
     ```
     git worktree remove --force ../REPOSITORY-impl-ISSUE_NO
     git branch -D impl-ISSUE_NO
     ```
   - Issue の `## 人手対応待ち` を示し、値を設定した後に同じ Issue で再実行すれば Phase 2 から再開できるとユーザーに報告する
3. implementer の `### 検証結果` に結果が `要verify` か `要人手` の行があっても、止める理由にしない。これらの検証は開発を止めないものとして扱い、PR 作成からマージまで進めて Phase 5 で人手検証 Issue に切り出すか、`DEFER_MANUAL` が `true` なら後回しにする（値が入るまで進まないものは setup の `人手対応待ち` で止まる）
4. 「設計判断が必要な論点」が「なし」でなければ Phase 2.5 に進む。「なし」であれば Phase 3 に進む

### Phase 2.5: 設計判断（PO エージェント・実装フェーズ）

implementer が挙げた設計判断の論点を **すべて 1 つのプロンプトに集約** し、**Agent ツールを `subagent_type: "po"` で 1 回だけ起動**して判断を得てください。

プロンプトには以下を含めてください:
- 全論点の内容を番号付きで列挙
- 各論点の選択肢と暫定実装
- Issue の内容（背景として）
- `ISSUE_URL` と見出し `## 設計判断` を渡し、判断全文を **PO エージェント自身が** `gh issue comment` で記録すること

PO エージェントの判断を受け取ったら:
1. 判断結果のサマリをユーザーに提示する
2. 暫定実装と判断が異なる論点があれば、Phase 2 で使用したのと同じエージェントを再度起動し、判断結果に基づいて修正させる。見出し `## 設計判断に基づく修正` で**修正差分のみ**を記録させる（実装内容の再掲は禁止）

### Phase 3: PR 作成

実装完了後、ワークツリーのブランチから PR を作成してください。
コミットメッセージ・PR タイトル・PR 本文の書式は
`${CLAUDE_PLUGIN_ROOT}/templates/commit-and-pr.md` を Read して従うこと。

1. ワークツリー内で変更をコミットする（未コミットの変更がある場合）。続けて「既定ブランチへの追従」を行い、実装中に進んだ既定ブランチを取り込む
   ```
   git add -A
   git commit -m "TITLE"          # 元 Issue のタイトルをそのまま使う
   ```
2. リモートにプッシュする
   ```
   git push -u origin HEAD
   ```
3. PR を作成する（タイトルはコミットメッセージと同じ文字列）
   ```
   gh pr create --head WORK_BRANCH --title "TITLE" --body "$(cat <<'EOF'
   Closes #ISSUE_NO

   ## 変更内容
   （実装内容の概要をここに記述）
   EOF
   )"
   ```
4. PR の URL を Issue にコメントとして記録する（見出し: `## PR 作成`）。これはオーケストレータが直接記録する。
   `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` の `## PR 作成` 節に従い、200 字以内で記録する。
   ```
   gh issue comment ISSUE_URL --body "## PR 作成

PR: <作成された PR の URL>"
   ```

### Phase 4: QA・CI 修正ループ

CI 修正の回数 N と、既定ブランチへの追従の回数 M を別々に数え（どちらも初期値 0。Phase 3 の追従は数えない）、それぞれ **最大 3 回** まで以下を繰り返してください。

#### 4a. CI チェック監視（qa エージェント）

**Agent ツールを `subagent_type: "qa"` で起動**し、CI チェックの監視を行わせてください。

プロンプトには以下を含めてください:
- PR 番号
- CI チェックが全て通過したら squash マージすること
- 本体モードでは、マージ後に削除するワークツリーとして `WORK_DIR`（`../REPOSITORY-impl-ISSUE_NO`）のパスを渡すこと。起動元モードでは削除対象を渡さないこと（qa は渡されたパスだけを削除する）
- `ISSUE_URL` と見出し（CI 通過時・マージ不可時は `## QA 結果`、CI 失敗時は `## CI 失敗 (N回目)` ※N は CI 修正の回数 + 1）を渡し、結果を **qa エージェント自身が** `gh issue comment` で記録すること
- 返答の 1 行目を `CI 通過` / `CI 失敗` / `要追従` / `マージ不可` のいずれかにすること

#### 4b. 結果に応じた分岐

qa の返答の 1 行目で分岐する。

**`CI 通過` の場合**: Phase 5（完了報告）に進む。

**`要追従` の場合**: 追従の回数 M を 1 増やす。3 を超えたら下の「打ち切り」を行う。超えなければ「既定ブランチへの追従」（見出しの M はこの回数）を行い、4a に戻る。CI 修正の回数 N は増やさない。

**`マージ不可` の場合**: 修正では解消できないため、ループせずに下の「打ち切り」を行う。

**`CI 失敗` の場合**: CI 修正の回数 N を 1 増やす。3 を超えたら下の「打ち切り」を行う。
1. **Phase 2 で使用したのと同じエージェント（`setup` または `implementer`）を起動**し、ワークツリー `WORK_DIR` 内で CI 失敗の原因を修正させる
   - プロンプトには失敗したチェック名・エラー内容を含めること
   - `ISSUE_URL` と見出し `## CI 修正 (N回目)` を渡し、修正内容を **エージェント自身が** `gh issue comment` で記録させること
2. ワークツリー内で変更をコミット・プッシュする
   ```
   git add -A
   git commit -m "fix(SCOPE): #ISSUE_NO の CI 失敗を修正する (N回目)"
   git push
   ```
3. 4a に戻り、再度 qa エージェントで CI チェックを監視する

**打ち切り**: N か M が 3 を超えた場合、または `マージ不可` の場合は、以下を実行して終了する。
理由（CI 修正の上限・追従の上限・マージ不可）は、打ち切りコメントとエスカレーション Issue の書き分けに使う。

1. 元 Issue に打ち切りコメントを記録（オーケストレータが直接記録）。
   `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` の `## CI 修正打ち切り` 節に従い、300 字以内で記録する。
   ```
   mkdir -p .tmp
   cat > .tmp/spira-comment-ISSUE_NO.md <<'EOF'
   （テンプレートに沿った本文）
   EOF

   wc -m .tmp/spira-comment-ISSUE_NO.md          # 300 字以内であることを確認する
   gh issue comment ISSUE_URL --body-file .tmp/spira-comment-ISSUE_NO.md
   ```
2. `escalated` ラベル付きのフォローアップ Issue を起票する。
   タイトルは `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` の「エスカレーション Issue のタイトル」節に従い、
   Conventional Commits スタイル（`fix(<scope>): #ISSUE_NO の CI 失敗を解消する`）で書く。打ち切りの理由が追従の上限・マージ不可でも同じタイトルにする（autopilot がこのタイトルでエスカレーションを見分けるため）。
   本文は同ファイルの「エスカレーション Issue の本文」節に従い、**500 字以内**とする。
   ```
   mkdir -p .tmp
   cat > .tmp/spira-issue-ISSUE_NO.md <<'EOF'
   （テンプレートに沿った本文）
   EOF

   wc -m .tmp/spira-issue-ISSUE_NO.md          # 500 字以内であることを確認する
   gh issue create --repo OWNER/REPOSITORY \
     --title "fix(SCOPE): #ISSUE_NO の CI 失敗を解消する" \
     --label escalated \
     --body-file .tmp/spira-issue-ISSUE_NO.md
   ```
3. ユーザーに状況を報告して終了する（Phase 5 は実行しない）。元 Issue はオープンのままとする。

### Phase 5: 完了報告

`## 実装内容` の検証結果に `要verify` か `要人手` の行が 1 行でもあり `DEFER_MANUAL` が `false` なら、`## 完了報告` の前に `escalated` ラベル付きの人手検証 Issue を 1 件起票する。どちらの行も無いとき、または `DEFER_MANUAL` が `true` のときは起票しない（後者は `## 完了報告` に後回しの行を書く）。
タイトルと本文は `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` の「人手検証 Issue のタイトル」「人手検証 Issue の本文」節に従い、本文は **1,500 字以内**とする。

```
mkdir -p .tmp
cat > .tmp/spira-issue-ISSUE_NO.md <<'EOF'
（テンプレートに沿った本文）
EOF

wc -m .tmp/spira-issue-ISSUE_NO.md          # 1,500 字以内であることを確認する
gh issue create --repo OWNER/REPOSITORY \
  --title "test(SCOPE): #ISSUE_NO の受け入れ基準を人の手で確かめる" \
  --label escalated \
  --body-file .tmp/spira-issue-ISSUE_NO.md
```

続けて `${CLAUDE_PLUGIN_ROOT}/templates/completion-report.md` の `## 完了報告` 節を Read し、それに従って
Issue にコメントを記録してください（見出し: `## 完了報告`・**500 字以内**）。これはオーケストレータが直接記録する。

```
mkdir -p .tmp
cat > .tmp/spira-comment-ISSUE_NO.md <<'EOF'
（テンプレートに沿った本文）
EOF

wc -m .tmp/spira-comment-ISSUE_NO.md          # 500 字以内であることを確認する
gh issue comment ISSUE_URL --body-file .tmp/spira-comment-ISSUE_NO.md
```

実装内容の再掲は禁止。詳細は `## 実装内容` コメントと PR の diff にある。

最後に、ユーザーへの最終報告として Issue URL と PR URL を含む簡潔なサマリーを出力してください。
