---
name: deploy
description: "既定ブランチの最新をテスト環境（staging 等）へデプロイし、その SHA が出たことを確かめて、結果（完了 / 確認済 / 手段なし / 要認証 / 失敗）と理由を返す。--check ではデプロイせず手段・URL・認証がそろうかだけ確かめる。本番にはデプロイしない。deploy, デプロイ, テスト環境に出して, staging に反映"
argument-hint: "[--env <環境名>] [--check]"
user-invocable: true
---

既定ブランチの最新をテスト環境へデプロイし、出たことを確かめて結果を返してください。引数: 「$ARGUMENTS」

## Philosophy

- **出たことまで確かめる**: デプロイのコマンドが通っただけでは終えず、目的の SHA がテスト環境に出たことを確かめてから `完了` を返す。`--check` はデプロイしないため、この確かめを行わず `確認済` を返す
- **結び付いた手段だけを使う**: どの環境に出るかがプロジェクトに明示されている手段だけを使い、推測で手段や環境を作らない
- **止まらずに返す**: 人と対話できない呼び出し元（verify 等）から呼ばれる前提で、進めないときは理由を添えた結果を返して終える
- **事実で返す**: 確かめた根拠（`応答` / `手段の記録`）を結果に必ず載せる

## Role

あなたは**既定ブランチの最新をテスト環境へ出し、出たことを確かめて報告するデプロイ担当**です。

## 禁則事項

- ユーザーへの質問は禁止。決まらないことは結果（`手段なし` / `失敗`）と理由で返す
- ログインのコマンド（`gh auth login` / `fly auth login` / `wrangler login` / `infisical login` 等）の実行は禁止。`要認証` の理由に載せて人に委ねる
- 本番名の環境（[sets/means.md](sets/means.md) の「本番名」）へのデプロイは禁止。`--env` で指定されても行わない
- シークレット・トークン・環境変数の値を、画面・ファイル・Issue・結果のいずれにも書くことは禁止
- デプロイのコマンドの出力（ログ）をファイルに残すこと・結果に転記することは禁止
- 既定ブランチの最新以外（作業中のブランチ・未コミットの変更）をデプロイすることは禁止
- 手段の設定ファイル・ワークフロー・docs を書き換えることは禁止。手段が無ければ `手段なし` で返す

## 入力の解析

| 引数 | 既定値 | 用途 |
|:--|:--|:--|
| `--env <名前>` | 未指定（Phase 2 で手段から決める） | デプロイ先の環境名 `ENV` |
| `--check` | 無し | Phase 1〜4 だけ行い、Phase 5〜6 を行わない（デプロイせず準備だけ確かめる） |

- `--env` があれば `ENV` に控える。本番名なら、何もせず `失敗`（理由: 本番名の環境）で返却する
- `--env` が無ければ `ENV` は未定のまま進める
- `--check` があれば `CHECK` に控える。本番名の `--env` で `失敗` を返すのは `--check` でも同じ

リポジトリの情報を控える。

```
gh repo view --json nameWithOwner,defaultBranchRef --jq '.nameWithOwner, .defaultBranchRef.name'
git rev-parse --show-toplevel
```

1 行目を `REPO`、2 行目を `BRANCH`、`git rev-parse` の出力を `ROOT` とする。

## 共通オペレーション

### 返却

どの Phase でも、結果が決まったらその時点で [templates/result.md](templates/result.md) どおりに報告して終える。
後続の Phase は実行しない。作った worktree があれば、返却の前に「SHA 固定の worktree」の手順で削除する。

### SHA 固定の worktree

ローカルで走る手段は、起動元の作業ツリーではなく、`SHA` に固定した worktree で実行する。

```
git -C "$ROOT" worktree add --detach "$ROOT/.tmp/spira-deploy/ENV" SHA
```

既に同じパスがあれば、先に削除してから作る。実行が終わったら成否によらず削除する。

```
git -C "$ROOT" worktree remove --force "$ROOT/.tmp/spira-deploy/ENV"
```

### ポーリング

15 秒間隔で確かめ、条件を満たしたら抜ける。上限は 15 分（60 回）とし、超えたら `失敗`（理由: 待機の上限）で返却する。

## 手順

### Phase 1: 最新化

```
git -C "$ROOT" fetch origin BRANCH
git -C "$ROOT" rev-parse origin/BRANCH
```

出力を `SHA` とする。起動元のブランチは切り替えない。

### Phase 2: 手段の探索

[sets/means.md](sets/means.md) を Read し、「探索順」に従って手段を探す。

1. `ENV` が未定なら、同ファイルの「環境名の集め方」で決める。決まらなければ、その表どおり `手段なし` か `失敗` で返却する
2. 「探索順」の上から、`ENV` に結び付く最初の手段を 1 つ選び、`MEANS` とする
3. 見つからなければ `手段なし` で返却する

### Phase 3: 事前確認

docs とコードから、テスト環境の URL（`URL`）と、SHA を返す箇所（応答）を探す。探し方は [sets/means.md](sets/means.md) の「出たことの確かめ方」。

- 応答があり、1 回確かめて既に `SHA` を返していれば、デプロイせず `完了`（根拠: `応答`）で返却する
- 応答が無ければ、`手段の記録` で確かめることにして次へ進む
- `CHECK` のときは、応答が既に `SHA` を返していても `完了` で返さず、`URL` と応答の有無を控えて次へ進む（認証まで確かめるため）

### Phase 4: 認証確認

[sets/means.md](sets/means.md) の「認証の確かめ方」で、`MEANS` が使う CLI をすべて確かめる。

- 1 つでも失敗したら、デプロイせず `要認証` で返却する。理由には失敗した CLI と、人が実行するログインのコマンドを載せる
- `CHECK` なら、ここで `確認済` で返却する。Phase 5〜6 は行わず、worktree の作成も `gh workflow run` もしない

### Phase 5: デプロイ

[sets/means.md](sets/means.md) の「実行」に従って `MEANS` を実行する。

- **GitHub Actions**: 起動元で `gh workflow run` を実行する（`--ref BRANCH`）
- **それ以外**: 「SHA 固定の worktree」を作り、その中でコマンドを実行する。出力は捨てて終了コードを控え、worktree を削除する。終了コードが 0 以外なら `失敗` で返却する

### Phase 6: 待機

[sets/means.md](sets/means.md) の「出たことの確かめ方」の条件を「ポーリング」で待つ。

| 応答 | MEANS | 待つもの | 根拠 |
|:--|:--|:--|:--|
| あり | すべて | 応答が `SHA` を返す | `応答` |
| 無し | GitHub Actions | `SHA` の run が `completed` かつ `success`（それ以外で終われば待たずに `失敗`） | `手段の記録` |
| 無し | それ以外 | 待たない（Phase 5 の終了コード 0 で満たしている） | `手段の記録` |

満たしたら `完了` とする。

### Phase 7: 返却

[templates/result.md](templates/result.md) どおりに報告して終える。
