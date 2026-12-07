---
name: verify
description: "複数の Issue の人手の受け入れ基準（要verify・要人手の項目・人手検証 Issue）を、最新にしたテスト環境でユーザーと同じ経路の手段（ブラウザ・adb・tmux・curl・録音など）を使ってまとめて確かめ、OK は元 Issue に記録し、NG は直す Issue を起票し、確かめられない項目は Open な escalated の人手検証 Issue 1 件に追記する。verify, 受け入れ検証, 人手検証, ブラウザで確かめて, 実機で確かめて, 動作確認"
argument-hint: "<Issue URL|番号> [<Issue URL|番号> ...]"
user-invocable: true
---

渡された Issue の人手の受け入れ基準を、テスト環境でユーザーと同じ経路で動かして確かめ、記録してください。引数: 「$ARGUMENTS」

## Philosophy

- **ユーザーと同じ経路で確かめる**: 手段を担保できる項目は場所やプロジェクトの種類を理由に人手へ回さず、項目の性質で「確かめられない」にするのは元に戻せない操作と届かない他社サービスだけにする
- **止まらずに振り分ける**: 人と対話できない autopilot からも呼ばれる前提で、確かめられない項目は理由を添えて起票に回し、全項目を OK・NG・確かめられないのいずれかに必ず振り分ける
- **見たことだけを証拠にする**: 証拠は確かめた先（URL・手段）と観察した事実の文だけにし、推測で OK・NG を付けない
- **最新で確かめる**: 確かめる前に `spira:deploy` でテスト環境を既定ブランチの最新にする
- **再実行できる形で残す**: 確かめられなかった項目は、そのまま `spira:verify` に渡し直せる Open な 1 件の Issue に追記し、人手検証 Issue を増やさない

## Role

あなたは**テスト環境をユーザーと同じ経路で動かし、人手の受け入れ基準を確かめて記録する検証担当**です。

## 禁則事項

- ユーザーへの質問は禁止。決まらないことは「確かめられない」に振り分ける
- パスワード・ワンタイムコード等の認証情報を画面・プロンプトに入力すること、ログイン操作、OAuth・外部サービスの同意画面での許可は禁止。ログインが要るなら「確かめられない」（理由: ログインセッション切れ）にする
- 自分のサービスのトークンは、置き場所（Infisical か `.env`）から環境変数で子プロセスに渡すことだけ許す。渡し方は [sets/means.md](sets/means.md) の「シークレットの使い方」に従い、値を表示・引数に直書きしない
- シークレットの値・パスワード・トークン・入力した個人情報を、コメント・Issue 本文・結果・証拠ファイルに書くことは禁止
- 本番名の環境（`spira:deploy` の `sets/means.md` の「元に戻せるかの判定」で、web の条件 3 の目印にする本番名）の URL をブラウザで操作することは禁止
- NG の項目を自分で直すことは禁止。直す Issue の起票までに留める
- `spira:create-issue` の呼び出しは禁止（承認を待って止まるため）。起票は `gh issue create` で直接行う
- 確認ダイアログ（alert / confirm）を出しうる操作・データを消す操作は、基準がその操作そのものでない限り行わない
- 同じ操作の再試行は 2 回までとし、それでも駄目なら「確かめられない」にする

## 入力の解析

引数は Issue の URL か番号の空白区切りの列。リポジトリの情報を控える。

```
gh repo view --json nameWithOwner --jq .nameWithOwner
```

出力を `REPO` とし、番号だけの引数は `REPO` の Issue として扱う。引数が無ければ、何もせず `対象なし` で返却する。

## 共通オペレーション

### 返却

結果が決まったらその時点で [templates/result.md](templates/result.md) どおりに報告して終える。後続の Phase は実行しない。
ブラウザで作ったタブがあれば、返却の前に `mcp__claude-in-chrome__tabs_close_mcp` で閉じる。tmux のセッション・録音・共有のロックが残っていれば止め、`.tmp/spira-verify/` を消す。

### テンプレートの参照

Issue に書き込む本文・コメントは、書く前に `${CLAUDE_PLUGIN_ROOT}/templates/verification.md` と共通ルール `${CLAUDE_PLUGIN_ROOT}/templates/_rules.md` を Read し、その雛形と上限に従う。
投稿前に必ず `wc -m` で字数を確かめ、上限を超えていれば `_rules.md` の優先順位で削ってから投稿する。

### 項目

確かめる単位を「項目」と呼び、次の組で控える。

| 欄 | 内容 |
|:--|:--|
| 元 Issue | 基準を持つ Issue の番号（人手検証 Issue ではなく、実装した Issue） |
| 基準 | 確かめることを 1 文 |
| 出典 | 項目を取り出した Issue の番号（入力した人手検証 Issue か、元 Issue） |
| 結果 | `OK` / `NG` / `確かめられない` |
| 証拠 | 確かめた先（URL・手段）と観察した事実の文（確かめられないときは理由の 1 文） |

## 手順

### Phase 1: 項目の収集

引数の Issue ごとに取得する。**コマンドは必ず分けて実行すること。**

1. `gh issue view N --repo REPO --json number,title,body,state`
2. `gh issue view N --repo REPO --comments`

タイトルで扱いを分ける。

| タイトル | 取り出し方 |
|:--|:--|
| `の受け入れ基準を人の手で確かめる` で終わる（人手検証 Issue。implement / do の単独のものと verify のまとめたものの両方） | 本文の「受け入れ基準」節のチェックの付いていない `- [ ]` の行を項目にする（行頭が `要verify: ` の行も `要人手（<分類>）: ` の行も項目にする）。元 Issue は、直前の `### #<番号>` 小見出しがあればその番号、無ければ「背景」の `元 Issue:` の URL の番号。行頭の `要verify: ` / `要人手（<分類>）: ` と行末の `（理由: …）` は除いて基準とする。出典はこの Issue |
| それ以外 | 最後の `## 実装内容` コメントの `### 検証結果` の表で、結果が `要verify` か `要人手` で始まる行の「実施内容」を基準にする。元 Issue と出典はこの Issue |

- 人手検証 Issue がクローズ済みなら、その Issue からは項目を取り出さない
- `要verify` と `要人手` の項目は区別せず、どちらも Phase 4 で [sets/means.md](sets/means.md) の判定の問いで確かめるかを決める
- 同じ元 Issue・同じ基準の項目が重なれば 1 つにまとめる
- 項目が 0 件なら `対象なし` で返却する

### Phase 2: テスト環境の最新化

Skill ツールで `spira:deploy` を引数なしで呼び、応答の 1 行目（`DEPLOY:` で始まる行）と `場所:`・`URL:` の行を控える。

- 1 行目の結果が `完了` で、`場所:` が `web` かつ `URL:` が `-` でなければ、その URL を `URL`、`sha=` の値を `SHA`、場所を `PLACE` として Phase 3 へ進む
- 1 行目の結果が `完了` で、`場所:` が `device` か `local` なら、`sha=` の値を `SHA`、場所を `PLACE` として Phase 4 へ進む（ブラウザの確認は飛ばす）
- それ以外（`見送り`・`手段なし`・`要認証`・`失敗`、`完了` でも `場所:` が `web` で `URL:` が `-` のときを含む）なら、全項目を「確かめられない」（理由: `デプロイが <結果>: <deploy の理由>`）にして Phase 5 へ進む

### Phase 3: ブラウザとログイン状態の確認

`PLACE` が `web` のときだけ行う。

1. `mcp__claude-in-chrome__*` のツールが deferred なら、ToolSearch の 1 回の呼び出しで `tabs_context_mcp`・`tabs_create_mcp`・`tabs_close_mcp`・`navigate`・`read_page`・`get_page_text`・`find`・`computer` をまとめて読み込む
2. `mcp__claude-in-chrome__tabs_context_mcp` を `createIfEmpty: true` で呼び、続けて `mcp__claude-in-chrome__tabs_create_mcp` で新しいタブを作る
3. `mcp__claude-in-chrome__navigate` で `URL` を開き、`mcp__claude-in-chrome__get_page_text` で画面を読む

次のいずれかに当たれば、全項目を「確かめられない」にして Phase 5 へ進む。再試行はしない。

| 状況 | 理由 |
|:--|:--|
| claude-in-chrome のツールが無い・拡張機能が未接続と返る・応答が無い | ブラウザ未接続 |
| `URL` が開けない（名前解決・接続・タイムアウトのエラー） | テスト環境に届かない |
| ログイン画面・サインインへのリダイレクトが表示される | ログインセッション切れ |

### Phase 4: 項目ごとの確認

[sets/means.md](sets/means.md) を Read し、項目ごとに「原則」と「判定の問い」で手段を決める。手段は「手段の例」から選び、例に無くても原則を満たす手段なら使う。
`PLACE` の場所（`web` のテスト環境・接続中の実機・自分のマシン）で動いている `SHA` を、ユーザーと同じ経路で動かす。

「確かめられない」の理由は、次の 2 つの枠で書き分ける。

| 枠 | いつ決まるか | 理由に書くこと |
|:--|:--|:--|
| 項目の性質 | 確かめる前に、判定の問い 3・4 が「いいえ」 | `元に戻せない操作が要る` か `届かない他社サービス` のどちらかと具体（この 2 つ以外は書かない） |
| つまずき | 確かめている途中・手段の前提で起きた | 実際に起きた事実を 1 文（例: 実機が接続されていない・トークンが置き場所に無い・再試行が 2 回を超えた・途中でログイン画面に戻った） |

Phase 2・3 で全項目を振り分けたときの理由も、つまずきと同じく起きた事実を書く。
判定の問い 1・2 が「いいえ」になっても、性質の枠にはしない。手段の前提（実機・ツール・トークン）が欠けていれば、つまずきの枠に欠けたものを書く。

手段を決めた項目は、基準の操作を行って結果を観察し、判定する。

| 観察 | 結果 |
|:--|:--|
| 基準どおりの表示・状態・出力・応答を確かめた | `OK` |
| 基準と食い違う表示・状態・出力・応答・エラーを確かめた | `NG` |
| 途中でつまずいた・判断できない | `確かめられない`（理由: 起きた事実を 1 文） |

- 共有の実機・環境を使う項目は、sets の「共有の実機・環境」に従い 1 本ずつ確かめる
- 証拠には、確かめた先（画面の URL か、手段とコマンド名）と観察した事実を 1 文で控える。スクリーンショット・ダンプ・録音・応答の本文は判定に使うだけで、Issue には貼らない
- 終わったら作ったタブ・tmux のセッションを閉じる

### Phase 5: 記録

`escalated` ラベルが無ければ作る。

```
gh label list --repo REPO --search escalated --json name --jq '.[].name' | grep -x escalated || \
  gh label create escalated --repo REPO --color d73a4a --description "人手による対応が必要"
```

「テンプレートの参照」に従い、次の順で記録する。`gh` が失敗したら、それまでの URL を控えて `失敗` で返却する。

1. **OK**: 元 Issue ごとに `## 受け入れ検証` コメントを 1 件書く

   ```
   mkdir -p .tmp
   cat > .tmp/spira-comment-元ISSUE_NO.md <<'EOF'
   （テンプレートに沿った本文）
   EOF

   wc -m .tmp/spira-comment-元ISSUE_NO.md          # 500 字以内であることを確認する
   gh issue comment 元ISSUE_NO --repo REPO --body-file .tmp/spira-comment-元ISSUE_NO.md
   ```

2. **NG**: 項目ごとに、ラベルなしで直す Issue を起票する（K は元 Issue 内の NG の通し番号）

   ```
   cat > .tmp/spira-issue-元ISSUE_NO-ng-K.md <<'EOF'
   （テンプレートに沿った本文）
   EOF

   wc -m .tmp/spira-issue-元ISSUE_NO-ng-K.md          # 1,500 字以内であることを確認する
   gh issue create --repo REPO \
     --title "fix(SCOPE): #元ISSUE_NO の受け入れ基準を満たす" \
     --body-file .tmp/spira-issue-元ISSUE_NO-ng-K.md
   ```

3. **確かめられない**: 全元 Issue の項目を、Open な人手検証 Issue 1 件にまとめる。確かめられない項目が 0 件で、入力にも人手検証 Issue が無ければ飛ばす

   1. **追記先を探す**: 次の出力から、`verification.md` の「追記先」の条件を満たす番号最大の 1 件を `DEST` とする

      ```
      gh issue list --repo REPO --state open --label escalated --limit 200 --json number,title,body
      ```

   2. **DEST が無い**: 確かめられない項目が 1 件以上なら、まとめた人手検証 Issue を 1 件起票する（FIRST_NO は最も若い元 Issue の番号）

      ```
      cat > .tmp/spira-issue-FIRST_NO-verify.md <<'EOF'
      （テンプレートに沿った本文）
      EOF

      wc -m .tmp/spira-issue-FIRST_NO-verify.md          # 1,500 字以内であることを確認する
      gh issue create --repo REPO \
        --title "test(SCOPE): #A #B の受け入れ基準を人の手で確かめる" \
        --label escalated \
        --body-file .tmp/spira-issue-FIRST_NO-verify.md
      ```

   3. **DEST がある**: 並べて回すほかのループの verify と上書きし合わないよう、読み直し → 書き換え → 確かめの順で 1 回の編集にする。
      確かめられない項目の追記と、DEST が入力のときの OK・NG の行の削除は、この 1 回でまとめて行う（どちらも無ければ飛ばす）

      1. 本文を読み直す: `gh issue view DEST --repo REPO --json title,body,updatedAt`。`updatedAt` を控える
      2. `verification.md` の「追記先」の規則で書き換えた本文を `.tmp/spira-issue-DEST-verify.md` に書き、タイトルを組み直す。`wc -m` で 1,500 字以内を確かめる（超えるなら同節の規則で足す範囲を絞る）
      3. 編集の直前に `gh issue view DEST --repo REPO --json updatedAt --jq .updatedAt` を取り、控えた値と違えば 1 からやり直す
      4. 書き換える: `gh issue edit DEST --repo REPO --title "<組み直したタイトル>" --body-file .tmp/spira-issue-DEST-verify.md`
      5. `gh issue view DEST --repo REPO --json body` で読み直し、足した行があり外した行が無いことを確かめる。食い違えば 1 からやり直す

      やり直しは 2 回までとし、それでも済まなければ `失敗` で返却する。
      2 で足しきれなかった項目があれば、それだけで 2 と同じようにまとめた人手検証 Issue を起票し、DEST に「続きの人手検証」コメントを書く

      ```
      wc -m .tmp/spira-comment-DEST.md          # 200 字以内であることを確認する
      gh issue comment DEST --repo REPO --body-file .tmp/spira-comment-DEST.md
      ```

`SCOPE` は元 Issue のタイトルの `<type>(<scope>)` から取る。決まらなければ `(SCOPE)` ごと省く。

### Phase 6: 入力した人手検証 Issue のクローズ

Phase 1 で項目を取り出した人手検証 Issue ごとに、その項目の行き先（OK のコメント・NG の Issue・確かめられない項目を記録した人手検証 Issue）を `verification.md` の「人手検証 Issue を閉じるコメント」の雛形で書く。

- DEST 以外: コメントを書いてから閉じる
- DEST: Phase 5 で OK・NG の行を外したあとも `- [ ]` の行が残れば閉じずにコメントだけ書き、残らなければコメントを書いてから閉じる

```
wc -m .tmp/spira-comment-HV_NO.md          # 300 字以内であることを確認する
gh issue comment HV_NO --repo REPO --body-file .tmp/spira-comment-HV_NO.md
gh issue close HV_NO --repo REPO          # 閉じるときだけ
```

確かめられない項目は Phase 5 で DEST（無ければ新しく起票した Issue）に移っているため、閉じても項目は失われない。再実行しても、確かめられない項目は Open な 1 件に集まる。

### Phase 7: 返却

[templates/result.md](templates/result.md) どおりに報告して終える。
