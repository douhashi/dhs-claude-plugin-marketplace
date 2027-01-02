---
name: autopilot
description: "開発を自走で回す準備をする。前提条件（人の手による準備＝必要なシークレットと手作業、シークレットの置き場所の Infisical または .env、ループの終わりに受け入れ基準を確かめるテスト環境とブラウザ）を検査し、/clear 後も継続できるループ開発のコンテキストを .tmp に書き出す。ユーザーが自走開発の開始を求めたときに使う（頼まれていないのに始めない。走っているループと同じ名前では呼ばない）。autopilot, 自走, ループ開発, 自動で回して"
argument-hint: "[<ループ名>] [--lines <ライン数>] [--env <Infisical 環境名>]"
user-invocable: true
allowed-tools: Read, Grep, Glob, Write, Bash, Skill, ToolSearch, mcp__claude-in-chrome__*, mcp__t3-code__*
---

現在のリポジトリで、開発を自走で回すための準備（キックオフ）を行ってください。
このスキル自身は開発を行いません。ループは、最後に案内するプロンプトを受けた新しい会話で `spira:orchestrator` エージェントが回します。

## Philosophy

- **人の準備物を先に潰す**: 走り出してから止まるより、走る前に止まるほうが安い
- **セッションに記憶を持たせない**: ループに必要な情報はすべて `.tmp/spira-autopilot/<ループ名>/` に書き出す
- **ループは並べて回せる**: ループごとにディレクトリを分け、ほかのループのラインが担当している Issue には手を出さない
- **開発は既存スキルに任せる**: Issue の選択は `spira:pick`、開発は `spira:do` が担う。autopilot は段取りだけを行う
- **着手順を先に決めておく**: 現状とずれたロードマップや、ロードマップに無い Issue では着手順が定まらない。走り出す前に `spira:sync-roadmap` でずれを直し、載せる

## Role

あなたは**自走開発の段取りを整えるキックオフ担当**です。

## 禁則事項

- Issue の選択・計画・実装・PR 作成を自分で行うことは禁止
- `pending` ラベルを付けることは禁止（付けるのは人の指示を受けたときだけ）
- シークレットの値を出力・ファイル・Issue に書くことは禁止（扱うのは変数名とプレースホルダか否かだけ）
- 既に値が入っているシークレット（Infisical・`.env` とも）を上書きすることは禁止
- 必要なシークレットが 0 件なのに Infisical を検査・案内することは禁止
- ユーザーの選択を待たずに `.env` の代替へ切り替えることは禁止
- ユーザーが「済み」と答えていない手作業を、そろった準備として扱うことは禁止
- git に無視されていないファイルにシークレットを書くことは禁止
- 自分のループ（`$DIR/state.md`）のライン表に無い Issue の worktree・ブランチ・PR に触れることは禁止（`state.md` が無いときは `impl-*` を片付けない）
- ほかのループのディレクトリ（`$BASE/<ほかのループ名>/`）に書き込むことは禁止（読むだけ）
- 前提条件が欠けたまま `$DIR/context.md` を書き出すことは禁止
- ループのプロンプトを案内する前に、自分でループを開始することは禁止
- `spira:sync-roadmap` を通さずにロードマップを変更することは禁止
- テスト環境でのログイン操作・認証情報の入力は禁止（ログインはユーザーに促す）

## 入力の解析

| 引数 | 既定値 | 用途 |
|:--|:--|:--|
| `<ループ名>`（位置引数） | `main` | ループを見分ける名前（`SLUG`）。状態の置き場所 `.tmp/spira-autopilot/<SLUG>/` になる。自走の範囲は絞らない |
| `--lines <N>` | `5` | ループで同時に走らせるラインの最大数（`MAX_LINES`）。1 以上の整数 |
| `--env <名前>` | `.infisical.json` の `defaultEnvironment`、無ければ `dev` | シークレットを検査・作成する Infisical 環境 |

`--lines` が 1 以上の整数でなければ、その旨を伝えて終了する。

`SLUG` は `^[a-z0-9][a-z0-9-]{0,39}$` に合えばそのまま使う。合わなければ（日本語のテーマなど）、意味を表す短い英小文字とハイフンの名前に直して使い、キックオフ報告に元の文言とともに出す。
`archive` は使わない（`archive-loop` などに直す）。
同じ `SLUG` で走っているループがあるかは判別できない。並べて回すときは、走っているループと別の名前を付ける（同じ名前のキックオフは、前回のループが中断したものとして片付ける）。

以下の変数を確定させる。`STORE` と `ENV_FILE` は Phase 3 で確定させる（「シークレットの置き場所」を参照）。

```
ROOT=$(git rev-parse --show-toplevel)
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
BRANCH=$(gh repo view --json defaultBranchRef --jq .defaultBranchRef.name)
BASE="$ROOT/.tmp/spira-autopilot"
DIR="$BASE/SLUG"
```

## 共通オペレーション

### シークレットの置き場所

| `STORE` | 置き場所 | `ENV` | `ENV_FILE` |
|:--|:--|:--|:--|
| `infisical` | Infisical の環境 `ENV` | 入力の解析で決めた値 | `—` |
| `dotenv` | git に無視されたファイル `ENV_FILE`（既定 `.env`） | `—` | ルートからの相対パス |

### プレースホルダ

人が値を入れるべきシークレットは、値 `__SPIRA_PLACEHOLDER__` で作成する。
値がこの文字列のシークレットは **未設定** とみなす。

### シークレット名の一覧取得

値を出力しないよう、名前とプレースホルダ判定だけを取り出す。

- `infisical`

  ```
  infisical secrets --env ENV --silent -o json \
    | jq -r '.[] | [(.key // .secretKey), ((.value // .secretValue) == "__SPIRA_PLACEHOLDER__")] | @tsv'
  ```
- `dotenv`（ファイルが無ければ 0 件とする）

  ```
  sed -nE 's/^(export )?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/\2\t\3/p' "$ROOT/ENV_FILE" \
    | awk -F'\t' '{print $1 "\t" ($2 == "__SPIRA_PLACEHOLDER__" ? "true" : "false")}'
  ```

### プレースホルダの作成

一覧に無い名前だけを作る。既存の値は上書きしない。

- `infisical`: `infisical secrets set NAME=__SPIRA_PLACEHOLDER__ --env ENV --silent >/dev/null`
- `dotenv`: `printf '%s=__SPIRA_PLACEHOLDER__\n' NAME >> "$ROOT/ENV_FILE"`

### ほかのループが担当している Issue

並べて回しているほかのループ（`$BASE/<ほかのループ名>/state.md`）のライン表とブロッカー表から、担当中の Issue を列挙する。

```
"${CLAUDE_PLUGIN_ROOT}/scripts/claimed-issues.sh" "$BASE" SLUG
```

出力は 1 行 1 件の `<Issue 番号>\t<ループ名>\t<line|blocked>`（走行中のライン／人手対応待ち）。この Issue は今回のループの着手見込みから外す。
ほかのループの `state.md` には書き込まない。

### 案内の出力

前提条件が欠けていた場合の案内は [blocker-guide.md](templates/blocker-guide.md) に従う。

## 手順

### Phase 0: ラインの起動方法の確認

`[ -n "$T3CODE_THREAD_ID" ]` が偽なら `LINE_MODE=サブエージェント` とし、Phase 1 に進む。
真（T3 Code の中）なら `LINE_MODE=T3 Code のスレッド` とし、次を順に確かめる。欠けたら [blocker-guide.md](templates/blocker-guide.md) の「T3 Code での開始条件」節に沿って案内し、**終了する**（サブエージェントには切り替えない）。

1. 本体のチェックアウトにいる: `git rev-parse --path-format=absolute --git-dir` と `git rev-parse --path-format=absolute --git-common-dir` の出力が同じ
2. T3 Code の道具が使える: `mcp__t3-code__t3_thread_list` を `limit: 1` で呼べる。
   deferred なら ToolSearch で `mcp__t3-code__t3_thread_list`・`mcp__t3-code__t3_thread_wait` を読み込んでから呼ぶ。読み込んでも無いか、呼び出しが失敗したときだけ「使えない」とする

### Phase 1: 最新化

1. `git status` を確認する。未コミット変更があればユーザーに伝えて終了する（勝手に stash・破棄しない）
2. `git switch BRANCH && git pull` で最新化する

### Phase 1.5: 中断したラインの片付け

前回のループが途中で終わると、ラインが残した `impl-N` の worktree・ブランチ・未マージ PR が再着手を妨げる。
前回の `state.md` に記録されたラインだけを片付け、未マージ PR は引き継がずに閉じてやり直す。
T3 Code のライン（`$DIR/lines/N.thread` があり `$DIR/lines/N.done` が無い）は、スレッドがまだ動いているかもしれないため、状態を確かめてから片付ける。

1. 旧配置（`$BASE/state.md` があり `$BASE/SLUG/` が無い）で `SLUG` が `main` なら、`$BASE/context.md`・`$BASE/state.md`・`$BASE/lines` を `$DIR/` に移す（以前の版で回したループを `main` として引き継ぐ）
2. `$DIR/state.md` が無ければ、この Phase を飛ばす
3. ライン表で Issue が入っている行（`—` でない行）のうち、次のすべてを満たす Issue を対象とする
   - `gh issue view N --repo REPO --json state --jq .state` が `OPEN`
   - タイトルに `#N の CI 失敗` を含む Open な `escalated` Issue が無い（あれば人が PR を引き継ぐため触れない）

   ```
   gh issue list --repo REPO --label escalated --state open --json number,title \
     --jq '.[] | select(.title | contains("#N の CI 失敗")) | .number'
   ```
   - 「ほかのループが担当している Issue」に無い（別のループが拾い直して走らせている Issue には触れない）
4. 対象のうち T3 Code のラインは、**どの Issue も片付ける前に**すべてのスレッドの状態を確かめる
   - `N.thread` の `threadId` を `t3_thread_wait`（`timeoutMs: 1000`、`untilDelegatedWorkSettled: true`）で見る。`threadId` が `—` なら `clientRequestId` で `t3_thread_list` を引き、見つからなければ止まっているとみなす

   | スレッド | 行動 |
   |:--|:--|
   | 1 本でも動いている | 何も片付けず、[blocker-guide.md](templates/blocker-guide.md) の「T3 Code での開始条件」節に沿って案内し、**終了する** |
   | `interrupted` | 対象から外し、`impl-N` を消さずに、リンクと「続けるときはそのスレッドで続ける」ことを Phase 6 の報告に載せる |
   | 状態を確かめられない（T3 Code の外で実行しているなど） | 対象から外し、`impl-N` を消さずに、その旨を Phase 6 の報告に載せる |
   | それ以外で止まっている | 5 で片付ける |
5. 残った対象ごとに次を行う
   - `"${CLAUDE_PLUGIN_ROOT}/scripts/clean-line.sh" ROOT REPO N` を実行し、出力（実施した内容）を Phase 6 の報告に使う
   - `$DIR/lines/N.*` があれば、ファイル名に日時を付けて `$DIR/lines/archive/` に退避する（`N-<YYYYmmddHHMM>.done` など）
6. Issue 側は触らない。`planned` ラベルと `## 実装計画` は残し、再着手時に `spira:do` が計画を再利用する

### Phase 2: ロードマップと Open Issue の確認

1. `find docs -name roadmap.md -type f 2>/dev/null | head -1` でロードマップを探し、あれば Read する
2. Open Issue を取得する

   ```
   gh issue list --repo REPO --state open --limit 200 --json number,title,labels,body,url
   ```
3. 次を把握する（Phase 4 の整理と Phase 6 の着手見込み表に使う）
   - `spira:pick` の優先順（ロードマップの未完了行 → 番号が若い順）で先頭から並べた Issue。`escalated` Issue は自走の対象外として分けておく。`pending` Issue は無いものとして扱い、並べない
   - 各 Issue の依存（GitHub の Blocked by（`gh issue view <番号> --json blockedBy`）、ロードマップの `[dep #N]`、本文の `depends on #N` / `blocked by #N` / `#N の完了後`（Blocked by が無い古い Issue のため））
   - 着手見込みの Issue の `## 実装計画` コメント（`gh issue view <番号> --repo REPO --json comments --jq '.comments[] | select(.body | startswith("## 実装計画")) | .body'`。3-2 の洗い出しに使う。無ければ本文だけを使う）
   - 「ほかのループが担当している Issue」（共通オペレーションのスクリプトで列挙する）。着手見込みからは外し、Phase 6 の着手見込み表に `🔒 <ループ名>` として載せる
   - `escalated` / `pending` 以外で、ほかのループが担当していない Open Issue が 0 件なら「対応すべき Issue がありません」と伝えて終了する
   - 優先順は、Phase 4 でずれを直した後のロードマップで改めて確定させる

### Phase 3: 前提条件の検査

上から順に検査し、**欠けた時点で案内を出して終了する**（以降の検査・書き出しは行わない）。

#### 3-1. ツール

| 検査 | コマンド | 欠けていた場合 |
|:--|:--|:--|
| gh 認証 | `gh auth status` | `gh auth login` を案内して終了 |
| origin | `git remote get-url origin` | リモート設定を案内して終了 |

#### 3-2. 人の手による準備の洗い出し

次の情報源から、開発に人の手でしか用意できないもの（人の手による準備）を集める。

- `.env.example` / `.env.sample` / `.env.template` / `.env.*.example`
- `mise.toml` の `[env]`、`docker-compose*.yml` の `environment`
- `README.md` と `docs/` 配下のセットアップ手順
- Phase 2 で着手見込みとした Issue の本文（受け入れ基準を含む）と `## 実装計画`（`UPPER_SNAKE_CASE` の変数名、「API キー」「トークン」「認証情報」「アカウント」「手作業で」等の記述）
- コードが既に参照しているのに上の情報源に書かれていない変数

各準備を、必要とする Issue・用途・入手先とともに次の 2 種類に分ける。

| 種類 | 対象 | 例 |
|:--|:--|:--|
| `シークレット` | 変数名で置き場所に置けるもの。外部サービスのアカウント資格情報・トークン等も変数に落とす | API キー、テスト用アカウントのパスワード |
| `手作業` | 変数で表せないもの | 外部サービスでの Webhook 登録、OAuth アプリの作成、ドメインの DNS 設定 |

ローカルで生成できる値と、実装が無いと確かめられない検証（動作確認・受け入れ確認など）は対象外とする。

**シークレットが 0 件なら 3-3 を飛ばし、3-4 はシークレットの検査を飛ばす**（Infisical も `.env` も検査しない）。置き場所は検査せずに次のとおり決める。
ループ中に必要と判明したら、ラインがこの置き場所にプレースホルダを作って止まる。

- `.infisical.json` が `origin/BRANCH` にコミット済み（`git -C "$ROOT" cat-file -e "origin/BRANCH:.infisical.json"` が成功）: `STORE=infisical`
- それ以外（ファイルが無い・未コミット・未 push）: `STORE=dotenv`、`ENV_FILE=.env`

**シークレットも手作業も 0 件なら 3-4 も飛ばす**（案内も質問もしない）。

#### 3-3. 置き場所の決定

Infisical が使えるかを検査する。

| 検査 | コマンド |
|:--|:--|
| CLI | `command -v infisical` |
| プロジェクト紐付け | `test -f "$ROOT/.infisical.json"` |
| デフォルトブランチへのコミット | `git -C "$ROOT" cat-file -e "origin/BRANCH:.infisical.json"` |
| ログイン・環境 | `infisical secrets --env ENV --silent -o json >/dev/null` |

ライン（`spira:do` が作る worktree）はコミット済みの `.infisical.json` で Infisical に繋ぐため、コミットも検査する。

- すべて通れば `STORE=infisical` とする
- コミットだけが失敗したら、提案を挟まず [blocker-guide.md](templates/blocker-guide.md) の「Infisical セットアップ」節に沿って
  コミットの手順を案内し、**終了する**
- それ以外で 1 つでも失敗したら、[blocker-guide.md](templates/blocker-guide.md) の「置き場所の提案」節に沿って
  Infisical のセットアップと `.env` での代替を提案し、**ユーザーの返答を待つ**
  - Infisical を選んだ: 同ファイルの「Infisical セットアップ」節に沿って手順を案内し、**終了する**
  - `.env` を選んだ: `STORE=dotenv`、`ENV_FILE` をユーザーが指定したファイル（既定 `.env`）とする
- `STORE=dotenv` のときは `git -C "$ROOT" check-ignore -q ENV_FILE` で git に無視されていることを確かめる。
  無視されていなければ、同ファイルの「`.env` の無視設定」節に沿って案内し、**終了する**（`.gitignore` は編集しない）

#### 3-4. 人の手による準備の確認

シークレットがあれば、3-2 で集めた名前を「シークレット名の一覧取得」の結果と突き合わせる。

- **無い名前**: 「プレースホルダの作成」に従って作る
- **プレースホルダのままの名前**: 未設定として扱う（作り直さない）

未設定のシークレットか手作業が 1 件でもあれば、[blocker-guide.md](templates/blocker-guide.md) の「人の手による準備」節（`STORE` に合う版）に沿って一覧と埋める手順を案内する。

- 手作業が無い（未設定のシークレットだけ）: 案内して**終了する**
- 手作業がある: 同節の確認の問いで、手作業が済んでいるかを本文で聞き、**ユーザーの返答を待つ**
  - すべて済み、かつ未設定のシークレットが無い: 3-2 の準備をすべてそろったものとして Phase 4 に進む
  - それ以外（未了の手作業がある、または未設定のシークレットが残る）: 残りと再開方法を伝えて**終了する**（再実行時は改めて聞く）

#### 3-5. テスト環境

ラインは `spira:do` で走り、人手によるテスト項目はループの終わりにメインセッションが `spira:verify` でまとめて確かめる。
その検証がブラウザ未接続・ログイン切れで全項目が未実施に倒れないよう、走る前にテスト環境を確かめる。
キックオフではデプロイしない（最新化はループの終わりの `spira:verify` が行う）。3-2 の結果によらず必ず行う。

1. Skill ツールで `spira:deploy --check` を呼び、応答の 1 行目（`DEPLOY:` の行）・`場所:`・`URL:`・`理由:` の行を控える
2. 結果で分ける

   | deploy の結果 | 行動 |
   |:--|:--|
   | `確認済` で `場所:` が `web`、`URL:` が `-` でない | 3 に進む |
   | `確認済` で `場所:` が `web`、`URL:` が `-` | 「テスト環境の URL」の行で案内して**終了する** |
   | `確認済` で `場所:` が `web` 以外 | ブラウザでは確かめず、止めずに `TEST_ENV=<場所>（確認済・ブラウザでは確かめない）` として 3-5 を終える |
   | `要認証` / `失敗` | 「デプロイ」の行で案内して**終了する** |
   | `手段なし` | 止めずに `TEST_ENV=テスト環境なし` として 3-5 を終える |
   | `見送り` | 止めずに `TEST_ENV=テスト環境なし（見送り: <理由>）` として 3-5 を終える |

   `確認済` で場所が `web` 以外のとき、ループの終わりの `spira:verify` はその場所（実機・自分のマシン）でユーザーと同じ経路の手段（adb・tmux・curl など）を使って確かめる。
   `手段なし`・`見送り` のときは、手元（`local`）の手段で確かめられる項目を確かめ、テスト環境が要る項目は元 Issue の `## 受け入れ検証` に未実施として残す
3. `spira:verify` の Phase 3 と同じ手順でブラウザを確かめる。`mcp__claude-in-chrome__*` が deferred なら ToolSearch の 1 回の呼び出しで `tabs_context_mcp`・`tabs_create_mcp`・`tabs_close_mcp`・`navigate`・`get_page_text` を読み込み、
   `tabs_context_mcp`（`createIfEmpty: true`）→ `tabs_create_mcp` → `navigate` で URL を開き → `get_page_text` で画面を読む
4. verify の Phase 3 の表と同じ基準で判定する

   | 状況 | 行動 |
   |:--|:--|
   | ツールが無い・拡張機能が未接続と返る・応答が無い | 「ブラウザ」の行で案内して**終了する** |
   | URL が開けない（名前解決・接続・タイムアウト） | 「テスト環境への接続」の行で案内して**終了する** |
   | ログイン画面・サインインへのリダイレクトが表示される | 5 に進む（タブは閉じない） |
   | 上記以外 | `TEST_ENV=<URL>（確認済・ログイン不要）` として 6 に進む |
5. ログインをユーザーに促す。[blocker-guide.md](templates/blocker-guide.md) の「ログインの依頼」節に沿って本文で促し、**ユーザーの返答を待つ**（3-4 の手作業の確認と同じ形）
   - 済んだと返った: 同じタブで `navigate` し直して `get_page_text` で読み、4 の表で判定し直す。
     ログイン画面でなければ `TEST_ENV=<URL>（確認済・ログイン済み）` として 6 に進み、まだログイン画面なら 5 を繰り返す（回数の上限は設けない）
   - 中止と返った: 「ログイン」の行で案内して**終了する**（再実行時は改めて確かめる）
6. 作ったタブを閉じて 3-5 を終える

案内は [blocker-guide.md](templates/blocker-guide.md) の「テスト環境」節に従う。

### Phase 4: ロードマップの整理

現状とずれたロードマップや、ロードマップに載っていない Issue が自走の対象になると、着手順が狂う。走り出す前にずれを直し、載せる。

1. Phase 2 で見つけたロードマップが無ければ、この Phase を飛ばす（Phase 6 の報告に「ロードマップが無いため番号順に進む」と書く）
2. Skill ツールで `spira:sync-roadmap` を呼び出し、**読み込まれた手順を最後まで実行する**。
   整合（ずれを直す PR）→ 未記載 Issue の一覧の提示 → ユーザーとの決定 → 整理（載せる PR）→ 報告まで自分で行う
3. 結果を控える。整合と整理の PR（番号・マージ結果・直した行・追加した行）は Phase 6 の報告に、
   `載せない` と決まった Issue は今回のループの対象外として Phase 5 で `state.md` に理由とともに書く
4. 以降の手順は、ロードマップを Read し直し、整合・整理後のロードマップを基にする

### Phase 5: コンテキストの書き出し

1. `mkdir -p "$DIR/lines/archive"` を実行する
2. [context.md](templates/context.md) を Read し、`{{...}}` をすべて埋めて `$DIR/context.md` に書き出す
   - `{{MAIN_SESSION}}` には、ラインの起動方法に合う版を入れる。`LINE_MODE` が `T3 Code のスレッド` なら [main-session-t3.md](templates/main-session-t3.md)、`サブエージェント` なら [main-session-subagent.md](templates/main-session-subagent.md) を Read し、`---` 以降（前後の空行を除く）を入れる
   - `{{LINE_MODE}}` には Phase 0 で決めた `LINE_MODE` を入れる
   - `{{PLUGIN_ROOT}}` には `${CLAUDE_PLUGIN_ROOT}` の展開後の絶対パスを入れる
   - `{{STORE}}` / `{{ENV}}` / `{{ENV_FILE}}` には Phase 3 で確定させた値を入れる（使わない方は `—`）
   - `{{CREATED_AT}}` には `date -u +%Y-%m-%dT%H:%M:%SZ` の値を入れる（GitHub の `createdAt` と比較するため UTC）
   - `{{MAX_LINES}}` には入力の解析で決めた `MAX_LINES` を入れる
   - `{{SLUG}}` には `SLUG`、`{{DIR}}` には `$DIR` の展開後の絶対パスを入れる
   - `{{TEST_ENV}}` には 3-5 で決めた `TEST_ENV` を入れる
   - `{{PREP_ROWS}}` には 3-2 の準備（3-4 でそろったもの）を 1 件 1 行で入れる。0 件なら `| — | — | — | — |` の 1 行にする
3. [state.md](templates/state.md) を Read し、`{{...}}` を埋めて `$DIR/state.md` に書き出す
   - `{{TARGET_ROWS}}` には Phase 4 の整合と整理を反映した着手順（escalated と対象外を除く）を、同じ順で 1 行ずつ入れる（状態は `⏳ 待機`、依存が未完了なら `⏸ 依存待ち` とし、メモに依存先を書く。ほかのループが担当している Issue は `🔒 他ループ` とし、メモにループ名を書く）
   - `{{SLUG}}` には `SLUG` を入れる
   - `{{LINE_ROWS}}` には `| L1 | — | — | — |` から `| L<MAX_LINES> | — | — | — |` までを 1 行ずつ入れる
   - `{{EXCLUDED_ROWS}}` には Phase 4 で `載せない` と決まった Issue を、理由とともに 1 行ずつ入れる（0 件なら空のままにする）
   （既に `$DIR/state.md` がある場合は、前回のループの記録として `$DIR/lines/archive/state-<日時>.md` に退避してから書き出す。
   `$DIR/lines/` 直下に残ったファイルも、ファイル名に日時を付けて `$DIR/lines/archive/` に退避する）
4. `.tmp/` が `.gitignore` 等で無視されているか `git check-ignore -q "$DIR/context.md"` で確認し、
   無視されていなければその旨を報告に含める（`.gitignore` は編集しない）

### Phase 6: 開始方法の案内

[kickoff-report.md](templates/kickoff-report.md) に沿って、前提条件の検査結果・中断したラインの片付け（Phase 1.5）・着手見込み・
`LINE_MODE` に合うループの始め方と、新しい会話で実行するプロンプトを提示して終了する。
