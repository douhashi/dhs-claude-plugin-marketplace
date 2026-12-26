#!/usr/bin/env bash
#
# lib/announce.sh のテスト。macOS の bash 3.2 でも通る構文だけで書く。
#
#   bash tts-notify/tests/announce.sh
#
# 一時ディレクトリにリポジトリ本体・worktree・git 外を作り、送り元 label と
# /announce の本文を検査する。失敗が 1 件でもあれば非 0 で終了する。
#
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/../lib/announce.sh"

failures=0

assert_eq() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

# assert_json <名前> <JSON> <jq の式>
assert_json() {
  if printf '%s' "$2" | jq -e "$3" >/dev/null 2>&1; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n  json: %s\n  expr: %s\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

# repeat <文字列> <回数>
repeat() {
  local out="" i=0
  while [ "$i" -lt "$2" ]; do
    out="$out$1"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

work="$(mktemp -d "${TMPDIR:-/tmp}/tts-notify-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# mktemp の返す経路が symlink 越し（macOS の /var → /private/var）でも比較を揃える。
work="$(cd "$work" && pwd -P)"

# --- source_label ------------------------------------------------------------
repo="$work/hailer"
git init -q "$repo"
git -C "$repo" -c user.name=t -c user.email=t@example.com \
  commit -q --allow-empty -m init
mkdir -p "$repo/sub/dir"
git -C "$repo" worktree add -q "$work/impl-42" 2>/dev/null
outside="$work/plain-dir"
mkdir -p "$outside"

assert_eq "label: リポジトリ本体" "Claude · hailer" "$(source_label "$repo")"
assert_eq "label: 本体のサブディレクトリ" "Claude · hailer" "$(source_label "$repo/sub/dir")"
assert_eq "label: worktree" "Claude · hailer/impl-42" "$(source_label "$work/impl-42")"
assert_eq "label: git 管理外" "Claude · plain-dir" "$(source_label "$outside")"

# 「Claude · hailer/」が 16 文字なので、worktree 名 48 文字で上限の 64 文字になる。
fit="$(repeat a 48)"
long="$(repeat b 49)"
long_ja="$(repeat あいうえお 10)"
git -C "$repo" worktree add -q "$work/$fit" 2>/dev/null
git -C "$repo" worktree add -q "$work/$long" 2>/dev/null
git -C "$repo" worktree add -q "$work/$long_ja" 2>/dev/null
long_outside="$work/$(repeat かきくけこ 12)"
mkdir -p "$long_outside"
cut_ja="Claude · hailer/$(repeat あいうえお 9)あい…"

assert_eq "label: 64 文字はそのまま" "Claude · hailer/$fit" "$(source_label "$work/$fit")"
assert_eq "label: 65 文字は切り詰める" "Claude · hailer/$(repeat b 47)…" "$(source_label "$work/$long")"
assert_eq "label: 長い日本語の worktree" "$cut_ja" "$(source_label "$work/$long_ja")"
assert_eq "label: 長い日本語の worktree（LC_ALL=C）" "$cut_ja" \
  "$(export LC_ALL=C; source_label "$work/$long_ja")"
assert_eq "label: 長い git 管理外" "Claude · $(repeat かきくけこ 10)かきくけ…" "$(source_label "$long_outside")"

# --- announce_body -----------------------------------------------------------
body="$(TTS_NOTIFY_PRESET='' TTS_NOTIFY_CUE=true announce_body "本文" "claude-stop" "Claude · hailer")"
assert_json "body: preset 無し" "$body" \
  '.text == "本文" and .task == "claude-stop" and .cue == true
   and .source.app == "claude-code" and .source.label == "Claude · hailer"
   and (has("preset") | not)'

body="$(TTS_NOTIFY_PRESET=juno TTS_NOTIFY_CUE=false announce_body "本文" "claude-notification" "Claude · hailer/impl-42")"
assert_json "body: preset 有り" "$body" \
  '.preset == "juno" and .cue == false and .task == "claude-notification"
   and .source.app == "claude-code" and .source.label == "Claude · hailer/impl-42"'

body="$(announce_body "本文" "claude-stop" "$(source_label "$work/$long")")"
assert_json "body: 長い worktree の label は 64 文字以内" "$body" '.source.label | length <= 64'

if [ "$failures" -ne 0 ]; then
  printf '%s failure(s)\n' "$failures"
  exit 1
fi
printf 'all passed\n'
