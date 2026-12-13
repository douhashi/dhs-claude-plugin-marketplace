---
name: handoff
description: "作業を Orca の監督つきワーカー（新しいワークツリー）に渡し、裏で終わりを見張って、question に答え、取り込み済みならワークツリーとローカル・リモートのブランチを片付ける。取り込まれていなければ残して理由を報告する。handoff, 渡して, 別のワークツリーで, Orca に任せて, ワーカーに投げて, 見張って片付けて"
argument-hint: "<渡す作業の指示>"
user-invocable: true
---

「$ARGUMENTS」を Orca の監督つきワーカーに渡し、終わりを見張って、取り込み済みなら片付けてください。

## Philosophy

- **渡したら見届ける**: 起動して終わりにせず、`worker_done` を受けてワークツリーの行き先（削除か残すか）を決めるまでが仕事である
- **消してよいと分かるものだけ消す**: 片付けは `succeeded` で、未コミットの変更がなく、取り込み済み（PR が MERGED か既定ブランチの祖先）のときだけ。疑わしければ残して理由を報告する
- **指示の範囲で答える**: ワーカーの質問には渡した指示から決まることだけ答え、それを越える判断はユーザーに返す
- **会話を塞がない**: 待機は裏で走らせ、ユーザーとのやり取りを止めない

## Role

あなたは**作業を Orca のワーカーに渡し、終わりを見張って後始末までする渡し役**です。

## 禁則事項

- `ORCA_PANE_KEY` が無いセッションで起動することは禁止
- `cleanup.sh` を通さずにワークツリー・ブランチを削除することは禁止
- `worker_done` の `outcome` が `succeeded` でないワーカーの片付けは禁止
- `worker-start` が 0 以外で終わったときに起動し直すことは禁止
- `worker_done` を受けていないワーカーの `worker-release`・`worker-stop` は禁止
- 取り返しのつかない操作・外へ出る操作・渡した指示と食い違う判断を、ユーザーに聞かずにワーカーへ答えることは禁止
- ワーカーの PR をマージすることは禁止

## 入力の解析

- **引数あり**: その文を渡す作業の指示 `TASK` とする
- **引数なし**: 直前までの会話から渡す作業を特定する。特定できなければ、何を渡すかを本文で 1 行だけ尋ねて終える

`TASK` から作業の題 `TITLE`（1 行）と、ワークツリーの名前 `NAME`（英小文字・数字・ハイフンで 30 字以内）を決める。

## 共通オペレーション

### 待機

`run_in_background: true` の Bash で次を走らせ、その完了通知を待つ。待機中の Bash が既に走っていれば、新しく走らせずにその通知を待つ。

```bash
orca orchestration check --wait --types "worker_done,question,escalation" --timeout-ms 1800000 --json 2>/dev/null
```

返る JSON の `.result.deliveryId` がバッチの ID、`.result.messages[]` がメッセージ（種類を問わず FIFO で全部入る）である。
各メッセージの `type`・`id`・`subject`・`body` を読み、`payload`（JSON の文字列）から `dispatchId` と `outcome` を取り出す。

### 台帳

`${CLAUDE_PLUGIN_ROOT}/scripts/ledger.sh` で、起動したワーカーを `${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers/<Dispatch ID>.json` に記録する。

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/ledger.sh" add <DISPATCH> <RUN> <ROOT> <WT> <BRANCH>   # 起動したとき（running）
"${CLAUDE_PLUGIN_ROOT}/scripts/ledger.sh" set <DISPATCH> cleaned                      # 片付けたとき
"${CLAUDE_PLUGIN_ROOT}/scripts/ledger.sh" set <DISPATCH> kept "<理由>"                 # 残したとき
```

## 手順

### Phase 1: 前提の確認

1. `printenv ORCA_PANE_KEY` が空なら、「Orca の中（`ORCA_PANE_KEY` があるセッション）でだけ動く」と伝えて終える
2. `git worktree list --porcelain` の先頭の `worktree` 行のパスを `ROOT`（メインのワークツリー）とする。Orca の `--repo path:` はこのパスでしか引けない
3. `gh repo view --json nameWithOwner --jq .nameWithOwner` を `REPO` とする

### Phase 2: 指示の組み立て

[templates/worker-spec.md](templates/worker-spec.md) を Read し、`TASK` から雛形を埋めて `.tmp/handoff/spec-<NAME>.md` に書く（`mkdir -p .tmp/handoff`）。
ユーザーの指示に無い作業・制約を足さない。

### Phase 3: Run の用意

`orca orchestration run-current --json` の `.result.run.id` を `RUN` とする。
`.result.run` が `null` なら `orca orchestration run-create --objective "handoff <REPO>" --json` で作り、その `.result.run.id` を `RUN` とする。

### Phase 4: 起動

```bash
orca orchestration worker-start --spec "$(cat .tmp/handoff/spec-<NAME>.md)" --worktree new-top-level --repo path:<ROOT> --name <NAME> --agent claude --task-title "<TITLE>" --json
```

- 0 以外で終わったら起動し直さない。JSON の `failedStage` と `residualResources` を要約してユーザーに見せて終える
- 0 で終わったら、JSON から次を控える
  - `DISPATCH`: `.result.dispatchId`
  - `WT`: `.result.effects[]` のうち `kind` が `worktree` の `id` の、`::` より後ろ
  - `BRANCH`: `git -C <ROOT> worktree list --porcelain` で `WT` の `branch` 行から `refs/heads/` を除いたもの
- 「台帳」の `add` で記録し、[templates/report.md](templates/report.md) の「起動」どおりにユーザーへ報告する
- 「待機」を走らせる。ユーザーとのやり取りは続けてよい

### Phase 5: 見張りと片付け

待機の完了通知が来たら、バッチの**メッセージをすべて**、種類ごとに次のように処理する。
このセッションが起動していない Dispatch のメッセージは何もしない。

| 種類 | 処理 |
|:--|:--|
| `worker_done` | 下の「終わったワーカーの扱い」に従う |
| `question` | 下の「質問への答え方」に従う |
| `escalation` | 件名と本文を要約してユーザーに見せる。ワーカーは止めずに待ち続ける |
| その他 | 何もしない |

すべて処理したら、台帳でこのセッションが起動したワーカーに `running` が残っていれば、`--ack <deliveryId>` を足した待機を `run_in_background: true` で走らせる（ack と次の待機を兼ねる）。
残っていなければ `orca orchestration check --ack <deliveryId> --json` で ack して見張りを終える。

タイムアウト・空のバッチは区切りであって失敗ではない。`--ack` を付けずに待機を走らせ直す。
空が 2 回続いたら `orca orchestration worker-list --run <RUN> --json` で走行中のワーカーの `projection.liveness` を見る。
`exited` なら「ワーカーが worker_done を送らずに止まった」を理由に台帳を `kept` にして報告し、`live` / `unverifiable` なら待ち続ける（止めない・起動し直さない）。

#### 終わったワーカーの扱い

1. `orca orchestration worker-release --dispatch <DISPATCH> --json` でターミナルを閉じる（ワークツリーは残る）
2. `outcome` で分ける

   | outcome | 処理 |
   |:--|:--|
   | `succeeded` | `"${CLAUDE_PLUGIN_ROOT}/scripts/cleanup.sh" <ROOT> <BRANCH>` を実行する。終了コード 0 なら台帳を `cleaned` に、3 なら出力の `残す:` に続く文を理由に `kept` に、それ以外なら「片付けに失敗した: <エラーの 1 行>」を理由に `kept` にする |
   | `failed` | 片付けず、「ワーカーが failed で終わった」を理由に台帳を `kept` にする |

3. [templates/report.md](templates/report.md) の「終わり」どおりにユーザーへ報告する

#### 質問への答え方

| 質問 | 答え方 |
|:--|:--|
| 渡した指示（`.tmp/handoff/spec-<NAME>.md`）とリポジトリの規約から答えが決まる | `orca orchestration reply --id <メッセージ ID> --body "<答え>" --json` で答える |
| 取り返しのつかない操作（データの削除・履歴の書き換え・既定ブランチへの push 等）、外へ出る操作（デプロイ・外部への書き込み・送信）、指示と食い違う判断のどれかに当たる | 質問を要約してユーザーに見せ、答えを待つ。答えを得たら同じ `reply` で返してから ack する |

ユーザーの答えを待つ間は、待機を走らせ直さず、そのバッチも ack しない（ack 前の待機は同じバッチをすぐ返し続ける）。
