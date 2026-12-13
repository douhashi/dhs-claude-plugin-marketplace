# プロジェクト規約

## 命名規則

- プラグイン名: `spira`
- スキル名: kebab-case（例: `setup-dev`, `run-cycle`）
- エージェント名: kebab-case（例: `planner`, `code-reviewer`）
- スクリプト: kebab-case（例: `validate-query.sh`）

## スキル名前空間

プラグインとしてインストールされた場合、全スキルに `spira:` が接頭辞として付く。

- `/spira:setup-dev`
- `/spira:implement`

## ディレクトリ構造

```
dhs-claude-plugin-marketplace/
├── .claude-plugin/
│   └── marketplace.json       # マーケットプレイスマニフェスト
├── spira/                     # プラグイン本体
│   ├── .claude-plugin/
│   │   └── plugin.json
│   ├── skills/
│   │   ├── autopilot/
│   │   │   ├── SKILL.md
│   │   │   └── templates/     # コンテキスト・状態・報告・案内のテンプレート
│   │   ├── architect/
│   │   │   ├── SKILL.md
│   │   │   ├── sets/          # 判断の材料（アーキテクチャセット・配布先の判定）
│   │   │   │   ├── _deploy.md
│   │   │   │   ├── web.md
│   │   │   │   ├── api.md
│   │   │   │   ├── cli.md
│   │   │   │   ├── desktop.md
│   │   │   │   └── mobile.md
│   │   │   └── templates/     # 出力の書式
│   │   │       ├── architecture-set.md
│   │   │       ├── proposal.md
│   │   │       └── architecture-doc.md
│   │   ├── brainstorming/
│   │   │   ├── SKILL.md
│   │   │   └── templates/     # スキル固有の出力テンプレート
│   │   │       ├── discussion-points.md
│   │   │       ├── dialogue.md
│   │   │       └── summary.md
│   │   ├── create-issue/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       └── issue-plan.md
│   │   ├── decide/
│   │   │   └── SKILL.md
│   │   ├── deploy/
│   │   │   ├── SKILL.md
│   │   │   ├── sets/          # 判断の材料（手段の探索・認証・実行・確かめ方）
│   │   │   │   └── means.md
│   │   │   └── templates/
│   │   │       └── result.md
│   │   ├── do/
│   │   │   └── SKILL.md
│   │   ├── explain/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       ├── dependencies.md
│   │   │       ├── facts.md
│   │   │       └── page.md
│   │   ├── implement/
│   │   │   └── SKILL.md
│   │   ├── pick/
│   │   │   └── SKILL.md
│   │   ├── mockup/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       ├── proposal.md
│   │   │       ├── mockup.md
│   │   │       ├── design-system.md
│   │   │       └── visualization.md
│   │   ├── plan/
│   │   │   └── SKILL.md
│   │   ├── request/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       └── investigation-report.md
│   │   ├── spike/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       ├── notes.md
│   │   │       ├── pr.md
│   │   │       └── report.md
│   │   ├── sync-roadmap/
│   │   │   ├── SKILL.md
│   │   │   └── templates/
│   │   │       └── roadmap-triage.md
│   │   ├── update-doc/
│   │   │   └── SKILL.md
│   │   ├── verify/
│   │   │   ├── SKILL.md
│   │   │   ├── sets/          # 判断の材料（手段の原則・判定の問い・手段の例）
│   │   │   │   └── means.md
│   │   │   └── templates/
│   │   │       └── result.md
│   │   └── ...
│   ├── agents/
│   │   ├── orchestrator.md
│   │   ├── planner.md
│   │   ├── implementer.md
│   │   ├── po.md
│   │   ├── qa.md
│   │   └── setup.md
│   ├── hooks/
│   │   └── hooks.json
│   ├── templates/             # Issue 本文・コメント・コミット/PR のテンプレート（SSoT）
│   │   ├── _rules.md
│   │   ├── issue-body.md
│   │   ├── commit-and-pr.md
│   │   ├── implementation-plan.md
│   │   ├── plan-revision.md
│   │   ├── design-decision.md
│   │   ├── implementation-result.md
│   │   ├── qa-result.md
│   │   ├── blocked.md
│   │   ├── verification.md
│   │   ├── roadmap-pr.md
│   │   └── completion-report.md
│   ├── scripts/               # スキル・エージェントが共有するシェルスクリプト
│   │   ├── claimed-issues.sh  # 並べて回すほかのループのラインが担当している Issue を列挙する（autopilot / orchestrator 共通）
│   │   ├── clean-line.sh      # 中断・失敗したラインの impl-N を片付ける。Orca の */impl-N はワークツリーを残して既定ブランチに戻す（autopilot / orchestrator 共通）
│   │   └── finish-line.sh     # 完了した Orca のラインのワークツリー impl-N とブランチ */impl-N を削除する（orchestrator）
│   └── README.md
├── handoff/                   # プラグイン: Orca に渡した作業の見張りと片付け
│   ├── .claude-plugin/
│   │   └── plugin.json
│   ├── skills/
│   │   ├── handoff/
│   │   │   ├── SKILL.md
│   │   │   └── templates/     # ワーカーへの指示・報告の書式
│   │   │       ├── worker-spec.md
│   │   │       └── report.md
│   │   └── sweep/
│   │       ├── SKILL.md
│   │       └── templates/     # 回収の報告の書式
│   │           └── report.md
│   ├── scripts/
│   │   ├── cleanup.sh         # 取り込み済みのワーカーのワークツリーとブランチを削除する
│   │   ├── ledger.sh          # 起動したワーカーの台帳を書く
│   │   └── sweep.sh           # 台帳に残ったワーカーを読み直して片付け、台帳を更新する
│   ├── tests/
│   │   ├── cleanup.sh         # cleanup.sh・ledger.sh のテスト
│   │   └── sweep.sh           # sweep.sh のテスト
│   └── README.md
├── docs/
│   ├── plugin-spec.md
│   ├── skills-spec.md
│   ├── agents-spec.md
│   ├── issue-format.md
│   └── conventions.md
└── CLAUDE.md
```

## スキル設計方針

- 副作用のあるスキル（デプロイ、コミット等）は `disable-model-invocation: true` を設定
- 読み取り専用のスキルは `allowed-tools` で制限する
- 大きなスキルは `SKILL.md` を 500 行以下に保ち、サポートファイルに分離する
- `description` にはユーザーが自然に使うキーワードを含める
- 出力の書式・分量の定義は SKILL.md 本文に直書きせず、テンプレートファイルに分離する
  - 複数スキル／エージェントで共有する書式（Issue 本文・コメント・ロードマップ PR）は `spira/templates/` に置き、`${CLAUDE_PLUGIN_ROOT}/templates/<name>.md` で参照する
  - 単一スキル専用の書式は `spira/skills/<skill>/templates/` に置き、相対 markdown リンクで参照する
- スキルが判断に使う材料（例: architect のアーキテクチャセット）は `spira/skills/<skill>/sets/` に置き、出力の書式を置く `templates/` と分ける

## エージェント設計方針

- 1 エージェント = 1 責務
- 読み取り専用タスクには `tools` でファイル編集を除外する
- 複雑な検証にはフックを活用する

## Issue テンプレート

- Issue 本文・コメントの書式と字数上限は `spira/templates/` 配下の markdown ファイルが単一ソース
- スキル・エージェントの本文に書式を直書きしない。`${CLAUDE_PLUGIN_ROOT}/templates/<name>.md` を参照させる
- 投稿は `--body-file` を使い、直前に `wc -m` で上限を確認する
- 詳細は @docs/issue-format.md

## スクリプト

- `scripts/` ディレクトリに配置
- shebang 行を含める（`#!/bin/bash` or `#!/usr/bin/env bash`）
- 実行権限を付与する（`chmod +x`）
- フック・スキル・エージェントからは `${CLAUDE_PLUGIN_ROOT}/scripts/...` で参照する

## コミットメッセージ

Conventional Commits スタイル（`<type>(<scope>): <説明>`）で書く。

- `type` の一覧と使い分けは `spira/skills/create-issue/templates/issue-plan.md` の「タイトルの書式」節が単一ソース
- implement / do が作るコミット・PR の書式は `spira/templates/commit-and-pr.md` が単一ソース
- 実装コミットと PR タイトルは、元 Issue のタイトルをそのまま使う
- spike が作るスパイク PR だけは `type` を `spike` に固定し、マージするかが未定であることを示す。書式は `spira/skills/spike/templates/pr.md` が単一ソース

## テスト

機能追加・変更後は必ず `claude --plugin-dir .` でローカルテストを行う。
