# 検証手段の判定

verify スキルが、項目ごとに確かめる手段を決め、試さずに `未実施` にするかを判定するときの材料。
手段は一覧ではなく例であり、例に無い手段でも原則と判定の問いを満たせば使う。
コマンドと引数は叩き台であり、実行時に `--help` で現行仕様と食い違えば `--help` に従う。

## 最終検証日

2026-12-08（adb 1.0.41（platform-tools 37.0.1） / tmux 3.8 / infisical 0.43.129 / OpenSSH 10.6p2 / curl 8.23.0 / pw-record（libpipewire 1.6.11） / ffmpeg n9.1）。
computer-use・テスト用メールボックス・iOS シミュレータ（`xcrun simctl`）は手元で確かめていない。

## 原則

**ユーザーと同じ経路で動かし、結果を観察できる手段を担保できるか**で決める。

- 同じ経路: ユーザーが触る入口（画面・実機のアプリ・PATH に入ったコマンド・公開している API・鳴る音）から動かす。開発用の近道（テストコード・内部関数の直接呼び出し・DB の直接書き換え）は使わない
- 観察できる: ユーザーが受け取る結果（表示・状態・出力・応答・音・届いたメール）を、事実の文にできる形で取り出せる
- 手段が担保できれば、場所（`web` / `device` / `local`）やプロジェクトの種類を理由に人手へ回さない

## 判定の問い

項目ごとに上から順に問う。

| 順 | 問い | いいえのとき |
|--:|:--|:--|
| 1 | ユーザーと同じ経路で動かせる手段があるか（下の「手段の例」から選ぶ） | 例に無い手段を探す。性質による理由にはしない |
| 2 | 結果を観察できる手段があるか | 同上 |
| 3 | 基準の操作は元に戻せるか（前の状態に戻すのに人の手が要らず、自分以外の利用者に届かない） | 試さずに `未実施`（理由: 元に戻せない操作が要る） |
| 4 | 使うサービスに確かめる場所から届くか。自分のサービスは届き、トークンが置き場所にあれば本物で確かめる | 他社サービスなら試さずに `未実施`（理由: 届かない他社サービス） |

## 試さない理由

項目の性質から試さないと決める理由は次の 2 つだけにし、`未実施` の理由としてだけ使う。理由の文には、具体（操作・サービス名）を続ける。

| 理由 | 当たる例 |
|:--|:--|
| 元に戻せない操作が要る | 実際の決済・課金、自分以外の利用者へのメール・通知・投稿の送信、本番名の環境の操作、実機のアプリのアンインストール（データが消える）、削除の取り消しが無いデータの削除 |
| 届かない他社サービス | 他社の OAuth の同意画面、通信会社経由の SMS の受信、他社アプリの画面の中でだけ起きる結果、確かめる場所からネットワークで届かない外部 API |

次は性質による理由ではなく、試したうえで起きた事実として `未実施` の理由に書く（SKILL.md の Phase 2〜4 の「つまずき」）。

- 実機が接続されていない・ツールが入っていない・自分のサービスに届かない・トークンが置き場所に無い
- 同じ操作の再試行が 2 回を超えた・途中でログイン画面に戻った

テスト環境が無いこと（`spira:deploy` が `手段なし` / `見送り`）は試さない理由にしない。手元（`local`）の手段で確かめられる項目は確かめ、手元に手段が無くテスト環境が要る項目だけを `未実施`（理由: `テスト環境なし: <deploy の結果>`）にする（SKILL.md の Phase 2・4）。

## 手段の例

| 確かめるもの | 動かす | 観察する |
|:--|:--|:--|
| Web の画面 | ブラウザ（claude-in-chrome）の `navigate`・`computer` | `get_page_text`・`read_page`・`find` |
| Android 実機のアプリ | adb（`am start`・`input`） | adb（`uiautomator dump`・`screencap`・`dumpsys`・`logcat`） |
| CLI・TUI | tmux（`send-keys`）・ssh | tmux（`capture-pane`）・終了コード・出力ファイル |
| API | curl | 応答のステータスと本文 |
| 音 | 鳴らす操作（CLI・API・実機） | 出力音の録音（`pw-record`）と `ffmpeg` の `volumedetect` |
| メール | 送る操作（画面・API） | テスト用メールボックスの API |
| デスクトップの GUI | computer-use のクリック・入力 | computer-use のスクリーンショット |
| 実機の代わり | エミュレータ（`emulator -avd`）・シミュレータ（`xcrun simctl`） | 実機と同じ |

途中の出力（画面のダンプ・スクリーンショット・録音・応答の本文）は `.tmp/spira-verify/` に置き、判定に使うだけで Issue には貼らない。

### Android 実機（adb）

アプリの入れ替えは `spira:deploy`（`installDebug`）が済ませる。verify は入れ替え・アンインストールをしない。
`adb devices` で状態が `device` の行がちょうど 1 台のとき、そのシリアルを `ANDROID_SERIAL` に入れて使う。

```
export ANDROID_SERIAL=<シリアル>
adb shell am start -n <applicationId>/<Activity>             # 起動する
adb shell input tap <x> <y>                                  # 押す（座標は uiautomator dump の bounds から取る）
adb shell input text '<入力する文字列>'                      # 入力する
mkdir -p .tmp/spira-verify
adb exec-out uiautomator dump /dev/tty > .tmp/spira-verify/ui.xml   # 画面の文言・状態を読む
adb exec-out screencap -p > .tmp/spira-verify/screen.png            # 画面を Read で見る
adb shell dumpsys notification --noredact | grep -A5 <applicationId>  # 通知を見る
adb logcat -d -t 200 | grep <applicationId>                          # ログを見る
```

### CLI・TUI（tmux・ssh）

場所が `local` なら PATH に入ったコマンドを、ユーザーと同じ形で起動する（`go run` などの開発用の起動はしない）。
対話がある CLI・TUI は tmux のセッションで動かし、画面を読む。

```
tmux new-session -d -s spira-verify -x 200 -y 50
tmux send-keys -t spira-verify '<コマンド>' Enter
tmux capture-pane -p -t spira-verify > .tmp/spira-verify/pane.txt
tmux kill-session -t spira-verify
```

別のホストで動くものは、docs に書かれたホストへ `ssh -o BatchMode=yes <ホスト> '<コマンド>'` で入る。
`BatchMode=yes` でパスワードを求められないようにし、鍵で入れなければ事実（ssh の鍵で入れない）を理由に書く。

### API（curl）

```
curl -sS --max-time 10 -o .tmp/spira-verify/resp.json -w '%{http_code}\n' <URL>
jq '<基準に要るフィールド>' .tmp/spira-verify/resp.json
```

トークンが要るときは下の「シークレットの使い方」で渡す。

### 音（録音）

出力デバイスのモニターを録音しながら鳴らす操作を行い、音量で鳴ったかを見る。無音は `max_volume` がおよそ `-90 dB` になる。

```
pw-record --target "$(pactl get-default-sink).monitor" .tmp/spira-verify/out.wav &
REC=$!
（鳴らす操作）
sleep <鳴り終わるまでの秒数>
kill -INT "$REC"
ffmpeg -hide_banner -i .tmp/spira-verify/out.wav -af volumedetect -f null - 2>&1 | grep max_volume
```

`max_volume` が `-60 dB` より大きければ鳴ったとみなす。鳴った内容まで基準にあるときは、文字起こしできる手段が手元にあるときだけ使う。

### テスト用メールボックス

プロジェクトの docs・開発環境にテスト用メールボックス（Mailpit・MailHog など）があるときだけ、その API で受信を読む（例: `curl -sS http://localhost:8025/api/v1/messages`）。
宛先がテスト用メールボックスに向かない送信は、自分以外に届くため「元に戻せない操作が要る」にする。

### デスクトップの GUI（computer-use）

computer-use のスキルを読み込み、スクリーンショットで画面を読み、クリック・入力で操作する。パスワード・認証情報の入力欄には入力しない。

## シークレットの使い方

自分のサービスのトークンは、置き場所（Infisical か `.env`）にあるときだけ、環境変数として子プロセスに渡す。値は画面・ファイル・コメントに出さない。

```
# Infisical（.infisical.json がある）
infisical run --env <環境> --silent -- sh -c 'curl -sS -H "Authorization: Bearer $API_TOKEN" -o .tmp/spira-verify/resp.json -w "%{http_code}\n" <URL>'

# .env
(set -a && . ./.env && set +a && curl -sS -H "Authorization: Bearer $API_TOKEN" -o .tmp/spira-verify/resp.json -w '%{http_code}\n' <URL>)
```

- 置き場所にあるかは、値を出さずに終了コードで確かめる: `infisical run --env <環境> --silent -- sh -c 'test -n "$API_TOKEN" && test "$API_TOKEN" != __SPIRA_PLACEHOLDER__'`
- 値をコマンドの引数に直書きしない。`$変数名` の参照は、上のように子プロセスの中で展開させる
- 値を表示するコマンド（`echo`・`printenv`・`env`・`set -x`・`infisical export`・`infisical secrets` の表示）は使わない
- 応答の本文はファイルに置き、基準に要るフィールドだけを `jq` で読む。トークン・個人情報を含むフィールドは転記しない

## 共有の実機・環境

接続中の実機・エミュレータ・出力音・テスト用メールボックス・ssh 先のホストは、ほかの検証と取り合うため並行させない。

- verify はループの後にメインセッションからだけ呼ばれる（ラインは呼ばない）。項目は 1 本ずつ順に確かめる
- 並べて回すほかのループの verify と重ならないよう、共有の実機・環境を使う間はロックを取る

  ```
  LOCKED=0
  for i in $(seq 60); do mkdir /tmp/spira-verify-shared.lock 2>/dev/null && { LOCKED=1; break; }; sleep 10; done
  （LOCKED=1 なら共有の実機・環境を使う項目を確かめる）
  rmdir /tmp/spira-verify-shared.lock
  ```

  10 分待っても取れなければ（`LOCKED=0`）、事実（共有の実機・環境をほかの検証が使っていた）を理由に書く
