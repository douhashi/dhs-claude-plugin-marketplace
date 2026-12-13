# dhs-claude-plugin-marketplace

Claude Code プラグインのローカルマーケットプレイス。

## マーケットプレイス構成

```
dhs-claude-plugin-marketplace/
├── .claude-plugin/
│   └── marketplace.json      # マーケットプレイスマニフェスト
├── spira/                    # プラグイン: 自律的開発サイクル支援
│   ├── .claude-plugin/
│   │   └── plugin.json
│   ├── skills/
│   │   └── <skill>/
│   │       ├── SKILL.md
│   │       ├── sets/         # そのスキルが判断に使う材料（任意。例: architect のアーキテクチャセット）
│   │       └── templates/    # そのスキル専用の出力テンプレート（任意）
│   ├── agents/
│   ├── templates/            # Issue 本文・コメントのテンプレート（プラグイン共通）
│   ├── scripts/              # スキル・エージェントが共有するシェルスクリプト
│   └── README.md
├── tts-notify/               # プラグイン: 通知の要約読み上げ（フック）
│   ├── .claude-plugin/
│   │   └── plugin.json
│   ├── hooks/
│   ├── bin/
│   ├── lib/
│   ├── tests/
│   └── README.md
├── handoff/                  # プラグイン: Orca に渡した作業の見張りと片付け
│   ├── .claude-plugin/
│   │   └── plugin.json
│   ├── skills/
│   │   ├── handoff/
│   │   │   ├── SKILL.md
│   │   │   └── templates/    # ワーカーへの指示・報告の書式
│   │   └── sweep/
│   │       ├── SKILL.md
│   │       └── templates/    # 回収の報告の書式
│   ├── scripts/              # cleanup.sh（片付け）・ledger.sh（台帳）・sweep.sh（回収）
│   ├── tests/
│   └── README.md
├── docs/                     # ドキュメント
└── CLAUDE.md
```

## プラグイン一覧

### spira

自律的な開発サイクルを支援するツール群を提供する Claude Code プラグイン。

- **ブレインストーミング**: 論点を洗い出し、1 つずつ対話で決着させ、Issue 化とドキュメント更新まで繋ぐスキル（`spira:brainstorming`）
- **構成決め**: 同梱のアーキテクチャセットを叩き台に、要件の根拠と調査の出典を添えて構成と配布先を提案し、承認後に `spira:update-doc` でドキュメントとしてまとめてから `spira:create-issue` で構成の立ち上げ Issue を起票するスキル（`spira:architect`）
- **モックアップ**: デザインスキル（`ui-ux-pro-max` 等）を使って画面ごとのモックアップをアーティファクトで提案し、承認後に `spira:update-doc` で `docs/mockups/` のモックアップと `docs/development/` のデザインシステム・ビジュアライゼーションのドキュメントを作成・更新するスキル（`spira:mockup`）
- **Issue 作成**: 作成予定 Issue を一覧表で提示し、承認を得てから起票するスキル（`spira:create-issue`）。Issue どうしの依存は既存の Open Issue とも照合し、GitHub の Blocked by で設定する。ロードマップには触れない
- **ロードマップ整備**: ロードマップのチェック状態・完了行のずれを直し、未記載の Open Issue を載せるかどうか・どこに載せるかをユーザーと決めて、それぞれ PR→マージまで行うスキル（`spira:sync-roadmap`）
- **解説**: 自然言語の質問に対して、コード・テスト・ドキュメントを調査し、読んでも確定しないことは実際に動かして確かめ、事実だけを図解中心の解説ページ（アーティファクト）で提示するスキル（`spira:explain`）。図とページの見た目に `diagram-design` と `ui-ux-pro-max` を使い、入っていなければユーザースコープへの導入と再起動を提案する
- **フィードバック**: フィードバックの内容を確認・調査し、起票が必要なら `spira:create-issue` で Issue を起票するスキル（`spira:request`）。画面の変更を伴う観点は、起票の前に `spira:mockup` でモックアップを提案し、承認後に PR→マージする
- **ドキュメント更新**: ドキュメントを更新し、PR 作成から CI 通過後のマージまで行うスキル（`spira:update-doc`）
- **設計判断**: コードベースとドキュメントを調査し、PO視点で設計判断を下すスキル
- **開発環境セットアップ**: `mise install` と `mise run setup` で整う環境を構築し、人手の設定が必要な値（置き場所に値が入っているものを除く）では Infisical のプレースホルダ作成（無ければ設定箇所の案内）と `## 人手対応待ち` の記録をして止まるエージェント（`spira:setup`）
- **計画策定**: GitHub Issue に基づいて実装計画を作成するスキル（`spira:plan`）。検証必須事項の検証担当は `implementer`（手元で完結）/ `qa`（CI）/ `verify`（共有の実機・テスト環境が要る）/ `人手（元に戻せない操作が要る）` / `人手（届かない他社サービス）` から選ぶ（分類の正本は `skills/verify/sets/means.md`）。`verify` / `人手` は Issue 本文の `## 人手によるテスト項目` の行から起こす（節の無い Issue は自動テストで担保できない受け入れ基準の行を読み替える）
- **実装サイクル**: 計画済み Issue を入力に、実装・PR 作成・CI 監視を自律実行するスキル（`spira:implement`）。手元で確かめ切れない人手によるテスト項目（`## 実装内容` の検証結果が `要verify` か `要人手（<分類>）`）は止まらずマージまで進め、人手検証 Issue は起票せず、`## 完了報告` の `- 人手によるテスト項目:` 行に件数を残す（項目は元 Issue に残り `spira:verify` が確かめる）。引数は Issue URL の形をしたものだけを読む
- **一気通貫サイクル**: 計画から PR マージまでを単一フローで実行するスキル（`spira:do`）。人手によるテスト項目の扱いは `spira:implement` と同じ。自走開発のラインでは、人手によるテスト項目はループの終わりに `spira:verify` でまとめて確かめる
- **スパイク**: テーマ（引数・Issue URL・会話の流れ）から仮実装で確かめる問いを立て、ワークツリーで仮実装してドラフト PR（`spike` ラベル）まで送り、問いへの答え（実現可・条件付きで実現可・実現不可・未確認）と発見・課題を報告して、現 PR をそのまま本実装にする（採用）・捨てて `spira:create-issue` で本実装を Issue 化する（作り直し）・見送るのいずれかを推奨付きで提案するスキル（`spira:spike`）。PR は自分でマージせず、承認の前に PR を動かさない
- **テスト環境へのデプロイ**: 既定ブランチの最新 SHA を、出す先が一意に定まる手段（mise タスク → `workflow_dispatch` の GitHub Actions → `fly.<env>.toml` / wrangler の `[env.<env>]` → Android の Gradle `installDebug`＋`adb devices` の実機ちょうど 1 台 → docs の手順）で、ユーザーと同じ形で動かせる場所（`web` / `device` / `local`。結果の `場所:` 行）へ出し、その SHA が出たこと（応答が無ければ手段の記録）を確かめて、結果（`完了` / `確認済` / `手段なし` / `要認証` / `見送り` / `失敗`）と理由を返すスキル（`spira:deploy`）。`--env` が無ければ手段から環境名を決める。出してよいかは場所の名前ではなく元に戻せるか（前の SHA の再実行で戻る・人の手が要らない・自分以外の利用者に届かない。本番名は `web` でだけその目印）で決め、戻せなければ `--check` でも `見送り` を返す。`--check` を付けるとデプロイと待機（Phase 5〜6）を飛ばし、手段・URL・認証がそろえば `確認済` を返す。ユーザーへの質問・ログインのコマンド・実機のアンインストールはしない
- **受け入れ検証**: 複数 Issue の `要verify` / `要人手` の行と、入力された既存の人手検証 Issue の受け入れ基準を、`spira:deploy` で最新にしたテスト環境（`手段なし` / `見送り` なら手元）で、ユーザーと同じ経路で動かし結果を観察できる手段（ブラウザ・adb・ssh・tmux での CLI 操作・computer-use・curl・出力音の録音・テスト用メールボックス・シミュレータなどの例。原則・判定の問い・例は `skills/verify/sets/means.md`）を使ってまとめて確かめ、結果を `OK` / `NG` / `未実施` に振り分けて、OK と未実施（理由付き）は元 Issue に `## 受け入れ検証` で記録し、NG は直す Issue（`fix(<scope>): #N の受け入れ基準を満たす`）を項目ごとに起票するスキル（`spira:verify`）。人手検証 Issue は起票せず、入力した既存の人手検証 Issue には行き先をコメントして（本文は編集しない）未実施が 0 件なら閉じる。未実施の理由は元に戻せない操作が要る・届かない他社サービス（この 2 分類は試さない理由としてだけ使う）・テスト環境なし・つまずきの事実のいずれかで、共有の実機・環境は 1 本ずつ確かめる。人に質問せず、ログイン・パスワード入力はしない（自分のサービスのトークンは置き場所から環境変数で渡し、値は出さない）
- **次タスク抽出**: 対応すべき Issue を 1 件抽出するスキル（`spira:pick`）。`pending` ラベル（「今はまだやらない」。人の指示でのみ代行で付ける）の Issue は選ばず、autopilot の対象にもロードマップにも入れない
- **自走開発**: 前提条件（人の手による準備＝必要なシークレットと変数で表せない手作業と、シークレットの置き場所の Infisical または `.env`。Infisical は `.infisical.json` のデフォルトブランチへのコミットまで求める。必要なシークレットが 0 件なら置き場所の検査は飛ばす。手作業は済んだかをユーザーに聞き、そろった準備は `context.md` でラインに渡す）を検査し、前回のループで中断したラインの `impl-N`（worktree・ブランチ・未マージ PR）を片付け、`spira:sync-roadmap` でロードマップのずれを直してロードマップ未記載の Issue を一緒に整理してからループ開発のコンテキストを `.tmp` に書き出すスキル（`spira:autopilot`）と、それに従い `spira:pick` → `spira:do` を最大 5 ライン（`--lines` で変更可）で回し、ループ名（位置引数。既定 `main`）ごとに `.tmp/spira-autopilot/<ループ名>/` へ状態を分けて別セッションで複数のループを並べて回せ（範囲は絞らず、ほかのループのラインが担当している Issue だけを `scripts/claimed-issues.sh` で外す）、ループ中に見つかったシステムを壊す不具合のロードマップへの追加と、ループ終了時のロードマップの整合修正（PR→マージ）を行いながら表で進捗を報告するエージェント（`spira:orchestrator`）。キックオフではデプロイせず、`spira:deploy --check` とブラウザ（claude-in-chrome）でテスト環境を確かめ（ブラウザ未接続・届かない・`要認証` / `失敗` なら止める。ログイン画面ならユーザーにログインを促して返答を待ち、読み直して進む。中止なら止める。`手段なし` と `見送り` は `テスト環境なし`、場所が `web` 以外の `確認済` はブラウザで確かめずにその場所として続ける）、ラインは `spira:do` で走り（人手検証 Issue は起票しない）、done / halt で orchestrator が ✅ の Issue を `state.md` の「受け入れ検証」節に記録して `VERIFY:` 行を出し、メインセッションが `spira:verify` でまとめて確かめて結果を表示する（「まとめて検証」。NG が起票されたらループを終えずに orchestrator へ戻り、システムを壊す不具合なら取り込んで直し、修正と元の Issue を確かめ直す。繰り返しは上限 3 回で halt する。ループは `claude --chrome --permission-mode bypassPermissions` で起動する）。ラインは orchestrator の報告の `LAUNCH:` 行を受けてメインセッションが起動するバックグラウンドの `general-purpose` サブエージェントで（`bypassPermissions` 前提）、完了通知を `lines/N.done` に書いて回収し、会話記録 `subagents/agent-<agentId>.jsonl` で事後調査できる。Orca 管理下（`ORCA_PANE_KEY` あり）では、ラインを `orca orchestration` の監督つきワーカーとして Orca のワークツリー `impl-<N>`（`--repo` で絞った一覧から引いた `path:` で指す。`name:` は別リポジトリの同名を掴むため使わない）で起動し、`worker_done`（`succeeded` / `failed`）か `exited` を `check --wait` で受けて `lines/N.done` を書く。✅ のラインは回収時とループ終了時にワークツリーとブランチ（ローカル・リモート）を削除し、⚠️ の再試行はそのワークツリーを既定ブランチに戻して使い回す
- **タスク管理**: `gh project` を操作するスキル群

### tts-notify

Claude の Stop / Notification を hailer の broker（`POST /announce`）へ渡し、
音声読み上げ＋モバイル通知するフックプラグイン。

- **薄い共通ディスパッチャ**: 2 イベントを単一 `dispatch.sh` に集約、`setsid`
  でデタッチして即 return（Claude を非ブロッキング）。常駐サービス不要
- **要約しない・秘密を持たない**: 生テキストと task 名を broker へ渡すだけ。口調
  （persona）・声・変換ルール・要約モデル・鍵・失敗時の degrade はすべて broker の責務
- **今ターンの本文の特定**: transcript は遅延フラッシュされ、hook 発火時点では最終
  本文がまだファイルに無い。`lib/extract.py` が「今ターンのものか」を判定し、確定
  するまでバウンド付きで待つ（素朴に末尾を採ると常に 1 つ前のメッセージを読む）
- **単一フライト**: atomic な `mkdir` ロックで、抽出〜POST 中の新イベントはドロップ（先がち）
- **送り元 label**: `/announce` に `source: {app: "claude-code", label}` を付ける。label はイベントの
  `cwd` から git で求め、本体は `Claude · <リポジトリ名>`、worktree は `Claude · <リポジトリ名>/<worktree 名>`、
  git の管理外は `Claude · <作業ディレクトリ名>`（`lib/announce.sh`。テストは `tests/announce.sh`）
- 詳細は `tts-notify/README.md`

### handoff

作業を Orca の監督つきワーカー（`orca orchestration worker-start`）に新しいワークツリーで渡し、
終わりを見張って片付けるプラグイン。見張るセッションが先に終わって残ったワーカーも回収できる。spira に依存せず、どのリポジトリでも使える。

- **渡して見張る**: スキル `handoff:handoff` が指示をテンプレート（`skills/handoff/templates/worker-spec.md`）で組み立てて起動し、
  裏の `orca orchestration check --wait` で `worker_done`・`question`・`escalation` を待って扱う。Orca の中（`ORCA_PANE_KEY` あり）でだけ動く
- **取り込み済みだけ片付ける**: `worker_done` が `succeeded` で、未コミットの変更がなく、PR が MERGED か既定ブランチの祖先のときだけ、
  `scripts/cleanup.sh` がワークツリーとローカル・リモートのブランチを削除する。満たさなければ残して理由を報告する（テストは `tests/cleanup.sh`）
- **台帳**: `scripts/ledger.sh` が `${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers/<Dispatch ID>.json` に 1 ワーカー 1 ファイルで記録する
- **残ったワーカーの回収**: スキル `handoff:sweep` が、台帳の `cleaned` でないワーカーを `scripts/sweep.sh` で Orca（`worker-show`）と GitHub（`cleanup.sh`）から読み直し、
  見張りと同じ条件で片付けて台帳を更新し、残したもの・走行中のものを理由付きの表で報告する。走行中のワーカーの見張りは再開しない（テストは `tests/sweep.sh`）
- 詳細は `handoff/README.md`

## ドキュメント

- @docs/plugin-spec.md : Claude Code プラグインの仕様まとめ
- @docs/skills-spec.md : スキルの仕様と作成方法
- @docs/agents-spec.md : エージェントの仕様と作成方法
- @docs/skill-format.md : スキルのセクション構造フォーマット定義
- @docs/agent-format.md : エージェントのセクション構造フォーマット定義
- @docs/conventions.md : このプロジェクトの規約
- @docs/issue-format.md : Issue 本文・コメントの書式と記述量の制約

## 開発指針

- **コードとドキュメントの同期**: スキル・エージェント・フック等を追加・変更・削除した場合は、対応する `docs/` 配下のドキュメントも必ず同時に更新する。コードだけ変更してドキュメントを放置しない。
- **計画時のドキュメント更新**: 実装計画を立てる際は、影響するドキュメントの更新タスクを必ず計画に含める。
- **Issue 記述はテンプレートに従う**: Issue 本文・コメントの書式と字数上限は `spira/templates/` が単一ソース。スキル・エージェント本文に書式を直書きしない。
- **スキルの出力もテンプレートに従う**: 特定スキルでしか使わない出力書式は `spira/skills/<skill>/templates/` に置き、SKILL.md からは相対リンクで参照する。SKILL.md 本文に書式を直書きしない。

## 開発

### マーケットプレイス登録

```bash
/plugin marketplace add /path/to/dhs-claude-plugin-marketplace
```

### プラグインインストール

```bash
/plugin install spira@dhs-claude-plugin-marketplace
```

### スクリプト一括操作（`scripts/`）

`claude plugin` CLI を叩くシェルスクリプト。**引数なしで全プラグイン対象**
（対象一覧は `.claude-plugin/marketplace.json` の `.plugins[].name` から動的
取得＝単一ソース。プラグイン追加時もスクリプト変更不要）。引数でプラグインを
指定するとそれだけが対象。共通処理は `scripts/lib.sh` に集約。

```bash
scripts/install.sh              # 全プラグインを登録＋インストール
scripts/install.sh tts-notify   # 指定プラグインのみ
scripts/uninstall.sh            # 全プラグインをアンインストール
scripts/update.sh               # 全プラグインを入れ直し（uninstall→登録→install）
```

実行後は Claude Code の再起動が必要。

### ローカルテスト（プラグイン単体）

```bash
claude --plugin-dir ./spira
```

### デバッグ

```bash
claude --debug --plugin-dir ./spira
```
