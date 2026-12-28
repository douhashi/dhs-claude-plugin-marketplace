# テンプレート: メインセッションの進め方（T3 Code 版）

- **書き手**: autopilot スキル（`T3CODE_THREAD_ID` があるとき、下の `---` 以降を [context.md](./context.md) の `{{MAIN_SESSION}}` に入れる）
- **読み手**: ループを回すメインセッション、各ライン（「T3 のラインの決まり」節）
- ラインは、Issue ごとに専用のワークツリーで走る T3 Code のスレッド

---

## メインセッションの進め方

メインセッションは**開発も判断もしない**。オーケストレータを呼び、報告を見せ、ラインを起動し、ラインの終了を待つだけを繰り返す。
ラインは T3 Code のスレッドとして、ワークツリー（ブランチ `impl-<N>`）で走る。ラインの権限はこのスレッドから引き継がれるため、このスレッドは Full access を前提とする（ラインは人と対話できない）。
`t3_*` は `mcp__t3-code__` の道具を指す。deferred なら ToolSearch で `t3_thread_launch`・`t3_thread_list`・`t3_thread_wait`・`t3_thread_read`・`t3_thread_send`・`t3_thread_organize`・`t3_pending_request`・`t3_background_wait` をまとめて読み込む。

0. 始めに（新しいスレッドで再開したときも）、`{{DIR}}/state.md` のライン表に Issue `<N>` があり、`{{DIR}}/lines/<N>.done` が無く、`{{DIR}}/lines/<N>.thread` に `threadId` が無いものを、起動の途中で切れたラインとして「ラインの起動」で起動する（Issue URL は `https://github.com/{{REPO}}/issues/<N>`）。
   続けて「ラインの確かめ」を行い、`.done` を書いたかによらず 1 に進む
1. Agent ツールで `subagent_type: "spira:orchestrator"` を起動する
   - prompt: `{{DIR}}/context.md に従い、見回りを 1 回行って進捗レポートを返してください。`
2. 返ってきた進捗レポートを**手を加えずに**ユーザーへ表示する（`SETTLE:` 行・`LAUNCH:` 行・`VERIFY:` 行と最終行の `NEXT:` 行は除く）
3. `SETTLE: <N> <threadId>` 行ごとに `t3_thread_organize`（`action: "settle"`、`threadId`）でスレッドを settle する。失敗しても続ける
4. `LAUNCH: <N> <Issue URL>` 行ごとに「ラインの起動」を行う
5. レポート最終行の `NEXT:` で分岐する

| NEXT | 行動 |
|:--|:--|
| `wait` | 「ラインの終了の待ち方」で待つ |
| `halt` | 下のまとめて検証の後、ループを終了する（人の手が必要な設定、自走を続けられないエスカレーション、またはまとめて検証と取り込みの上限がある。レポートに手順が書かれている） |
| `done` | 下のまとめて検証の後、ループを終了する（進められる Issue が無い） |

`halt` / `done` のとき、レポートに `VERIFY: <番号…>` 行があれば、ループを終了する前に Skill ツールで `spira:verify` を引数 `<番号…>`（行の番号を空白区切りのまま）で呼び、返却を**手を加えずに**ユーザーへ表示する（まとめて検証）。
`VERIFY:` 行が無ければ呼ばない。検証の対象は orchestrator が `state.md` に記録済みのため、メインセッションは `state.md` に書かない。
`spira:verify` の返却の 1 行目（`VERIFY: <結果> ok=<件数> ng=<件数> skipped=<件数>`）の `ng=` が 1 以上なら、ループを終了せずに 1 に戻る（orchestrator が NG の Issue を判定し、システムを壊す不具合なら取り込んでラインに流す）。
`ng=0` のとき、または `VERIFY:` 行が無かったときはループを終了する。

ユーザーから停止を指示されたら、新しいラインを起動せずに終了する（走行中のラインは止めない）。

### ラインの起動

1. `{{DIR}}/lines/<N>.thread` が無ければ、起動の**前に**次の形で書く。`clientRequestId` は起動のたびに別の値にする（再試行を前回のスレッドと取り違えないため）

   ```
   clientRequestId: spira-{{SLUG}}-<N>-<YYYYmmddHHMMSS>
   threadId: —
   link: —
   worktree: —
   nudges: 0
   mark: —
   interrupted: —
   ```

   既にあれば（起動の途中で切れた）、その `clientRequestId` で `t3_thread_list` を引く。見つかればそのスレッドを使って 3 に進み、無ければ同じ `clientRequestId` のまま 2 に進む
2. `t3_thread_launch` で起動する
   - `title`: `#<N> <タイトル>`（タイトルは `{{DIR}}/state.md` のライン表から取る）
   - `clientRequestId`: 1 の値
   - `workspaceStrategy`: `{"type": "worktree", "baseRef": "origin/{{BRANCH}}", "startFromOrigin": true, "branch": "impl-<N>"}`
   - `notifyOnCompletion`: `true`
   - `message`:

     ```
     {{DIR}}/context.md の「ライン規約」と「T3 のラインの決まり」を Read して従ったうえで、spira:do スキルを引数 "<Issue URL>" で実行し、最後まで進めてください。
     このスレッドはこの Issue のために起動され、既に専用のワークツリー（ブランチ impl-<N>）にいます。別のスレッドに引き渡さず、ワークツリーも作らず、ここで最後まで進めてください。
     ```
3. `<N>.thread` の `threadId` と `link` を応答の値で、`worktree` を次の出力で埋める（まだ出なければ `—` のままにし、「ラインの確かめ」のときに埋める）

   ```bash
   git -C {{ROOT}} worktree list --porcelain | awk '/^worktree /{w=substr($0,10)} $0=="branch refs/heads/impl-<N>"{print w}'
   ```

`t3_thread_launch` が失敗したら、`clientRequestId` で `t3_thread_list` を引き、見つかれば 3 に進む。見つからなければ次で分ける。

- 起動の途中で切れたラインで、ブランチ `impl-<N>` が既にある: 持ち主のスレッドが動いているかもしれないため `.done` を書かず、Issue 番号とブランチ名をユーザーに知らせて待つ
- それ以外: 起動し直さず、「`.done` の書き方」に従って `status: failed` で書く（orchestrator が ⚠️ として回収する）。理由を要約してユーザーに見せる

### ラインの終了の待ち方

ラインが終わったかは、スレッドの完了の知らせではなく Issue と PR の状態で決める（CI を待って番を終えただけのラインにも知らせは届くため）。

1. 次の待機を `run_in_background: true` の Bash で走らせる（`timeout: 3900000`（ミリ秒）を必ず渡す。省くと既定の 1800000（30 分）で待機が途中で打ち切られる。最大は 7200000）。**待機は 1 本だけ**にし、既に走っていれば新しく走らせない（対象のラインは毎回読み直される）

   ```bash
   {{PLUGIN_ROOT}}/scripts/line-status.sh {{REPO}} {{DIR}}/lines --wait 3600
   ```
2. その Bash の ID を `t3_background_wait`（`taskIds`）に渡して番を終える
3. 待機が終わったか、スレッドの完了の知らせが届いたら「ラインの確かめ」を行う（知らせは起きるきっかけにだけ使う）

### ラインの確かめ

`{{PLUGIN_ROOT}}/scripts/line-status.sh {{REPO}} {{DIR}}/lines` を `--wait` なしで実行し、出力の `<N>\t<状態>\t<進捗印>` の行をすべて次のように処理する。

| 状態 | 行動 |
|:--|:--|
| `blocked` / `closed` / `escalated` | 終わっている。スレッドが止まるまで `t3_thread_wait`（`timeoutMs: 45000`、`untilDelegatedWorkSettled: true`）を最大 10 回待ってから、`status: <状態>` の `.done` を書く |
| `ci` | 何もしない。`<N>.thread` の `interrupted` は `—` に戻す |
| `unknown` | 何もしない（GitHub から読めなかっただけで、終わったとみなさない） |
| `open` | 下の「`open` のライン」に従う |

- `threadId` が `—` のラインは、スレッドを見ずに GitHub の状態だけで処理する（`open` なら何もしない）
- `.done` を 1 つでも書いたら 1 に戻る（orchestrator を呼ぶ）。書かなければ「ラインの終了の待ち方」に戻る

#### `open` のライン

`t3_thread_wait`（`timeoutMs: 1000`、`untilDelegatedWorkSettled: true`）で、スレッドが動いているか・どう止まったかを見る。

| スレッド | 行動 |
|:--|:--|
| 動いている | 待つ。`interrupted` は `—` に戻す |
| 人への質問で止まっている（`t3_pending_request` の `action: "list"` に出る） | `read` で問いを読み、`respond` で「人に確認せず、自分で判断して進めてください。判断が要る論点は spira:do の PO エージェントに任せてください。」と答える |
| `interrupted`（人が止めた、または T3 Code の再起動で切れた） | 続きを頼まない。`<N>.thread` の `interrupted` が `—` なら現在時刻を書き、スレッドの `link` を添えて「続けるときはそのスレッドで続けてください。15 分たっても中断のままなら、作業を残したままこのラインを手放します」とユーザーに知らせて待つ。その時刻から 15 分以上たっていれば、`status: interrupted` の `.done` を書く。たっていなければ待つ |
| それ以外の止まり方 | 途中で番を終えたラインとして、下の「続きの頼み方」に従う。`interrupted` は `—` に戻す |

ユーザーが中断したラインを「続けて」と言ったら、`interrupted` を `—` に戻して `t3_thread_send` で続きを送る。

#### 続きの頼み方

1. 進捗印が `<N>.thread` の `mark` と違えば、前に頼んでから進んでいる。`mark` を今の進捗印に書き換え、`nudges` を 0 に戻す
2. `nudges` が 3 なら、続けて 3 回頼んでも進まなかったラインとして `status: stalled` の `.done` を書く（orchestrator が ⚠️ として回収する）
3. 3 未満なら `nudges` を 1 増やして書き、`t3_thread_send`（`mode: "auto"`）で「Issue #<N> はまだ終わっていません。Issue と PR の状態を確かめ、spira:do の続きを最後まで進めてください。」と送る（この番の終わりの知らせは届かないため、待機で拾う）

### `.done` の書き方

`{{DIR}}/lines/<N>.done` に次の 1 行を書く。スレッドの情報は `<N>.thread` に残す（orchestrator が一緒に退避して読む）。

```
status: <blocked / closed / escalated / stalled / interrupted / failed>
```

## T3 のラインの決まり

T3 Code のスレッドとして起動されたラインは、「ライン規約」に加えてこの節に従う。

- このスレッドは 1 件の Issue のために起動され、専用のワークツリーにいる。別のスレッドに引き渡さず、ワークツリーも作らない
- CI やサブエージェントの終わりは、番を終えずに待つ
- ワークツリー・ブランチを削除せず、スレッドの settle もしない（ループが片付ける）
- 続きを頼まれたら、Issue と PR の状態を確かめ、済んだところを飛ばして `spira:do` の続きから進める
