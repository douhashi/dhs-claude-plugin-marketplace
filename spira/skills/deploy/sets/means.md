# デプロイ手段の判定

deploy スキルが、出す先（場所）と手段を探し、元に戻せるかを判定し、認証を確かめ、実行し、出たことを確かめるときの材料。
コマンドと引数は叩き台であり、実行時に `--help` で現行仕様と食い違えば `--help` に従う。

## 最終検証日

2026-12-08（gh 2.105.0 / flyctl 0.4.77 / wrangler 4.171.0 / infisical 0.43.129 / adb 1.0.41（platform-tools 37.0.1） / mise 2026.11.14）

## 場所

ユーザーと同じ形で動かせる場所を出す先にする。手段ごとに次の 3 つのいずれかに決める。

| 場所 | 意味 | 当てはまる手段 |
|:--|:--|:--|
| `web` | ブラウザで開くテスト環境 | 下の 2 つ以外 |
| `device` | 接続中の実機（Android） | Android（Gradle＋adb）、または `run` に `adb ` / `installDebug` を含む mise タスク |
| `local` | 自分のマシン | 環境名が `local` の mise タスク |

## 元に戻せるかの判定

出してよいかは、場所の名前ではなく元に戻せるかで決める。次の 3 つをすべて満たすときだけ出す。1 つでも満たさなければ `見送り` とし、満たさなかった条件と具体を理由にする。

| 条件 | 満たさない例 |
|:--|:--|
| 1. 前の SHA で同じ手段を再実行すれば戻る | `versionCode` がコミットごとに増える Android アプリ（前の SHA はダウングレードで拒まれる） |
| 2. 再起動・再ログイン・データ消去など人の手が要らない | 実行後に人が再起動する手順、署名不一致で入れ替えにアンインストールが要る実機 |
| 3. 自分以外の利用者に届かない | 場所が `web` で環境名が本番名 |

条件 2 の再起動・再ログインは、`mise tasks info <task> --json` の `description` と、その手段を説明する docs の記述に、
実行の後に人が行うものとして `reboot` / `restart` / `再起動` / `再ログイン` / `logout` があるかで判定する。
`run` にコマンドとして書かれた再起動（`systemctl --user restart` 等）は手段の中で済むため数えない。
署名不一致は実行するまで分からないため、Phase 5 の実機への入れ替えで判定する（「実行」節）。

本番名は、条件 3 を場所が `web` のときに満たさない目印としてだけ使う。環境名に次のいずれかを含む（大文字小文字を区別しない）ものを本番名とする。
`device` と `local` では名前を見ない。

- `prod`（`production` を含む）
- `live`
- `本番`

## 探索順

上から順に探し、出す先が一意に定まるもの（環境名 ENV に明示的に結び付くか、接続中の実機がちょうど 1 台）だけを手段として採る。
同じ ENV に複数の手段が見つかったら、最初に見つかった 1 つだけを使う。

| 順 | 手段 | 探し方 | 結び付く環境名 |
|--:|:--|:--|:--|
| 1 | mise タスク | `mise tasks ls --json` のタスク名 | `deploy:<env>` / `deploy-<env>` / `deploy_<env>` の `<env>`。`apply:local` / `apply-local` / `apply_local` は `local` |
| 2 | GitHub Actions | `.github/workflows/*.yml` / `*.yaml` のうち `on:` に `workflow_dispatch` を持つもの | ジョブの `environment:`（文字列か `name:`）の値。無ければファイル名 `deploy-<env>.yml` の `<env>` |
| 3 | fly.io | リポジトリ直下の `fly.<env>.toml` | ファイル名の `<env>` |
| 3 | Cloudflare（wrangler） | `wrangler.toml` の `[env.<env>]` か、`wrangler.json` / `wrangler.jsonc` の `env.<env>` | `<env>` |
| 4 | Android（Gradle＋adb） | リポジトリ直下に `gradlew` があり、`build.gradle` / `build.gradle.kts`（直下かモジュール）に `com.android.application` か `android.application` を含む。`adb devices` で状態が `device` の行を数える | `device` |
| 5 | docs のデプロイ手順 | `docs/` 配下で、見出しかコマンドに環境名を含むデプロイ手順 | 手順に書かれた環境名 |

採らないもの:

- 環境名が書かれていない手段（`deploy` だけのタスク、`fly.toml` だけ、`[env.*]` の無い wrangler 設定）。どの環境に出るか決められないため
- GitHub Actions で、ENV を渡す入力（`environment` / `env`）以外に `required: true` で既定値の無い入力を持つもの
- docs の手順で、対話の入力やログインを含むもの
- Android で `adb devices` の `device` の行が 0 件のもの（出す先が無い）

Android で `device` の行が 2 件以上なら、出す先が一意に決まらないため `失敗`（理由に候補のシリアルを並べる）とする。

## 環境名の集め方

`--env` が無いとき、探索順のすべての手段から結び付く環境名を集め、重複をまとめる。
場所が `web` で本番名のものは、ほかに候補があれば除く（本番名だけなら残し、可逆判定で `見送り` にする）。

| 集まった環境名 | ENV |
|:--|:--|
| 0 件 | 決まらない（`手段なし`） |
| 1 件 | その環境名 |
| 2 件以上で `staging` を含む | `staging` |
| 2 件以上で `staging` を含まない | 決まらない（`失敗`。理由に候補を列挙する） |

## 認証の確かめ方

手段が使う CLI ごとに確かめる。mise タスクと docs の手順は、実行するコマンドに現れる CLI（`mise tasks info <task> --json` の `run` で確かめる）を対象にする。
出力は捨て、終了コードだけを見る。ログインのコマンドは実行せず、`要認証` の理由に載せて人に委ねる。

| CLI | 確かめるコマンド | 人が実行するログイン |
|:--|:--|:--|
| gh（GitHub Actions） | `gh auth status >/dev/null 2>&1` | `gh auth login` |
| fly | `fly auth whoami >/dev/null 2>&1` | `fly auth login` |
| wrangler | `npx wrangler whoami >/dev/null 2>&1` | `npx wrangler login` |
| infisical | `infisical secrets --env <手段が使う環境> --silent -o json >/dev/null 2>&1` | `infisical login` |

## 実行

| 手段 | 実行するコマンド | 実行する場所 |
|:--|:--|:--|
| mise タスク | `mise run <task>` | SHA 固定の worktree |
| Android（Gradle＋adb） | `ANDROID_SERIAL=<シリアル> ./gradlew installDebug` | SHA 固定の worktree |
| GitHub Actions | `gh workflow run <file> --ref <BRANCH>`（ENV を渡す入力があれば `-f <入力名>=<ENV>` を足す） | 起動元（リモートで走る） |
| fly.io | `fly deploy -c fly.<env>.toml --remote-only` | SHA 固定の worktree |
| Cloudflare（wrangler） | `npx wrangler deploy --env <env>` | SHA 固定の worktree |
| docs のデプロイ手順 | 手順に書かれたコマンド | SHA 固定の worktree |

ローカルで走る手段（GitHub Actions 以外）は、出力を `>/dev/null 2>&1` で捨て、終了コードだけを見る。
デプロイのログにはシークレットが混ざりうるため、画面にもファイルにも残さない。

Android は、出力を `grep -c INSTALL_FAILED_UPDATE_INCOMPATIBLE` に渡して数だけを見る（`set -o pipefail` で `./gradlew` の終了コードを保つ）。
終了コードが 0 以外で数が 1 以上なら、署名不一致で入れ替えにアンインストール（データ消去）が要るため、アンインストールせず `見送り` とする。

## 出たことの確かめ方

テスト環境に SHA を返す箇所（応答）があればそれで確かめ、無ければ手段の記録で代える。

| 根拠 | 確かめ方 | 出たとみなす条件 |
|:--|:--|:--|
| 応答 | `curl -fsS --max-time 10 <応答の URL>` | 本文に SHA（40 桁か、先頭 7 桁以上）が含まれる |
| 応答（実機） | `adb -s <シリアル> shell dumpsys package <applicationId> \| grep -m1 versionName` | `versionName=` の値に SHA（先頭 7 桁以上）が含まれる |
| 手段の記録（GitHub Actions） | `gh run list --workflow <file> --commit <SHA> --event workflow_dispatch --limit 1 --json databaseId,status,conclusion,url` | `status` が `completed` かつ `conclusion` が `success` |
| 手段の記録（ローカルの手段） | 実行したコマンドの終了コード | `0` |

応答の箇所は、docs（デプロイ・運用の手順）とコード（`/version` / `/health` / `/api/version` などの経路、`<meta name="version">` などの埋め込み、`GIT_SHA` / `COMMIT_SHA` / `SOURCE_VERSION` のような SHA を受け取る設定）から探す。
実機は、`applicationId`（`build.gradle` / `build.gradle.kts`）の `versionName` に SHA を埋め込む設定（`git rev-parse` 等）があるときだけ応答ありとする。
GitHub Actions で `completed` かつ `success` 以外の `conclusion` になったら、待たずに `失敗` とする。
