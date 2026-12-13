# handoff

作業を Orca の監督つきワーカー（`orca orchestration worker-start`）に新しいワークツリーで渡し、
裏で終わりを見張って、取り込み済みならワークツリーとブランチを片付ける Claude Code プラグイン。
どのリポジトリでも使える。

## インストール

```
/plugin install handoff@dhs-claude-plugin-marketplace
```

## スキル

| スキル | 説明 |
|:--|:--|
| `handoff:handoff` | 指示をワーカーに渡し、`worker_done`・`question`・`escalation` を `orca orchestration check --wait` で待って扱い、`worker_done` が `succeeded` で取り込み済みなら片付ける |

```
/handoff:handoff README の誤字を直して PR を作って
```

- Orca の中（`ORCA_PANE_KEY` があるセッション）でだけ動く
- ワーカーは PR を作ったところで終える（マージまでは見張らない）。PR が Open のまま終わったら、ワークツリーを残して理由を報告する
- `question` は渡した指示の範囲で決まるものだけ答え、取り返しのつかない操作・外へ出るもの・指示と食い違うものはユーザーに聞く
- セッションが終わった後に残ったワーカーの回収は扱わない

## 片付けの条件（`scripts/cleanup.sh ROOT BRANCH`）

次をすべて満たすときだけ、ワークツリー（Orca の登録ごと）とローカル・リモートのブランチを削除する。

1. `worker_done` の `outcome` が `succeeded`（スキルが判定する）
2. ワークツリーに未コミットの変更（未追跡のファイルを含む）が無い
3. PR が MERGED、またはブランチが `origin` の既定ブランチの祖先である

満たさなければ `残す: <理由>` を出して終了コード 3 で終える。対象が無ければ何もせず 0 で終える（何度実行してもよい）。

## 台帳（`scripts/ledger.sh`）

起動したワーカーを 1 ワーカー 1 ファイルで記録する。

```
${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers/<Dispatch ID>.json
```

| 項目 | 内容 |
|:--|:--|
| `dispatch` / `run` | Orca の Dispatch ID と Run ID |
| `root` / `worktree` / `branch` | メインのワークツリー、ワーカーのワークツリー、そのブランチ |
| `status` | `running`（走行中）/ `kept`（残した）/ `cleaned`（片付けた） |
| `reason` | `kept` の理由 |
| `started_at` / `updated_at` | 記録した時刻（UTC） |

マシン単位の資源を指すため、アカウント（`CLAUDE_CONFIG_DIR`）の外に置く。
書き手は見張るセッションだけで、一時ファイルに書いてから `mv` で置き換える。

## テスト

```bash
bash handoff/tests/cleanup.sh
```

一時ディレクトリに bare の origin と clone を作り、stub の `orca`・`gh` で片付けの条件と台帳を確かめる。
