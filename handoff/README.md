# handoff

作業を Orca の監督つきワーカー（`orca orchestration worker-start`）に新しいワークツリーで渡し、
裏で終わりを見張って、取り込み済みならワークツリーとブランチを片付ける Claude Code プラグイン。
見張るセッションが先に終わって台帳に残ったワーカーも、後から回収できる。
どのリポジトリでも使える。

## インストール

```
/plugin install handoff@dhs-claude-plugin-marketplace
```

## スキル

| スキル | 説明 |
|:--|:--|
| `handoff:handoff` | 指示をワーカーに渡し、`worker_done`・`question`・`escalation` を `orca orchestration check --wait` で待って扱い、`worker_done` が `succeeded` で取り込み済みなら片付ける |
| `handoff:sweep` | 台帳に残ったワーカー（`cleaned` でないもの）を Orca と GitHub から読み直し、片付けの条件を満たすものを片付けて台帳を更新し、結果を表で報告する |

```
/handoff:handoff README の誤字を直して PR を作って
```

- Orca の中（`ORCA_PANE_KEY` があるセッション）でだけ動く
- ワーカーはユーザーの指示が求めるところ（PR の作成まで、またはマージまで）で終える。見張る側はマージを待たず、PR が Open のまま終わったら、ワークツリーを残して理由を報告する
- `question` は渡した指示の範囲で決まるものだけ答え、取り返しのつかない操作・外へ出るもの・指示と食い違うものはユーザーに聞く
- セッションが終わった後に残ったワーカーは `handoff:sweep` で回収する

## 回収（`handoff:sweep`）

```
/handoff:sweep
```

見張るセッションが先に終わると、終わったワーカーのワークツリーが台帳に `running` のまま残る。
sweep は台帳の `running` / `kept` の各ワーカーを `scripts/sweep.sh` で読み直し、次のように扱う。

| Orca の状態（`worker-show` の `projection.outcome` / `projection.liveness.verdict`） | 扱い | 台帳 |
|:--|:--|:--|
| `succeeded` | ターミナルが閉じていなければ `worker-release` してから `cleanup.sh` で片付ける | `cleaned`。残せば `kept`（`残す:` の理由） |
| `failed` | 片付けない | `kept`（ワーカーが failed で終わった） |
| outcome が無く `exited` | 片付けない | `kept`（ワーカーが worker_done を送らずに止まった） |
| outcome が無く `live` / `unverifiable` | 走行中として報告するだけ（見張りは再開しない） | 変えない |
| Dispatch が無い（`dispatch_not_found`） | 片付けない | `kept`（Orca に Dispatch が無い） |
| Orca から読めない | 応答を理由に報告するだけ | 変えない |

`kept` も毎回読み直すため、残した後で PR がマージされたワーカーは次の sweep で片付く。
`scripts/sweep.sh` は 1 ワーカー 1 行で `<Dispatch>\t<cleaned|kept|running>\t<ブランチ>\t<ワークツリー>\t<理由>` を出し、終了コードは判定によらず 0 である。
Orca の中（`ORCA_PANE_KEY` があるセッション）でだけ動き、ワーカーの停止・PR のマージはしない。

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
書き手は見張るセッションと sweep で、一時ファイルに書いてから `mv` で置き換える。

## テスト

```bash
bash handoff/tests/cleanup.sh
bash handoff/tests/sweep.sh
```

一時ディレクトリに bare の origin と clone を作り、stub の `orca`・`gh` で片付けの条件と台帳（`cleanup.sh`）、
台帳の各状態に対する回収の判定（`sweep.sh`）を確かめる。
