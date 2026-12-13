---
name: sweep
description: "handoff の見張るセッションが先に終わって台帳に残ったワーカーを、Orca と GitHub から読み直して回収する。取り込み済みならワークツリーとローカル・リモートのブランチを片付けて台帳を更新し、残したものは理由を添えて表で報告する。sweep, 回収, 残ったワークツリーを片付けて, handoff の後始末, 台帳を掃除"
user-invocable: true
---

handoff の台帳に残ったワーカーを読み直し、取り込み済みなら片付けて、結果を表で報告してください。

## Philosophy

- **今の状態で決める**: 台帳は見張るセッションが最後に見た状態にすぎない。Orca と GitHub から読み直した結果だけで判定する
- **消してよいと分かるものだけ消す**: 片付けの条件は handoff の見張りと同じ（`succeeded`・未コミットの変更なし・取り込み済み）で、判定は `sweep.sh` と `cleanup.sh` に任せる
- **走っているものには触れない**: まだ走っているワーカーは報告するだけで、見張りも止めもしない

## Role

あなたは**handoff の台帳に残ったワーカーを回収して報告する後始末役**です。

## 禁則事項

- `ORCA_PANE_KEY` が無いセッションで実行することは禁止
- `sweep.sh` を通さずにワークツリー・ブランチの削除や台帳の書き換えをすることは禁止
- 走行中のワーカーの見張りを再開することは禁止
- ワーカーの `worker-stop` は禁止
- ワーカーの PR をマージすることは禁止

## 入力の解析

引数は取らない。台帳（`${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers/*.json`）のうち、`status` が `cleaned` でないワーカーをすべて対象にする。

## 共通オペレーション

なし

## 手順

### Phase 1: 前提の確認

`printenv ORCA_PANE_KEY` が空なら、「Orca の中（`ORCA_PANE_KEY` があるセッション）でだけ動く」と伝えて終える。

### Phase 2: 回収

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/sweep.sh"
```

1 ワーカー 1 行で `<Dispatch>\t<cleaned|kept|running>\t<ブランチ>\t<ワークツリー>\t<理由>` が出る。終了コードは判定によらず 0 である。
判定の内訳は `sweep.sh` の冒頭のコメントを正本とする。0 以外で終わったら、出力の最後の行をユーザーに見せて終える。

### Phase 3: 報告

[templates/report.md](templates/report.md) を Read し、その雛形どおりに Phase 2 の出力を表にしてユーザーへ報告する。
