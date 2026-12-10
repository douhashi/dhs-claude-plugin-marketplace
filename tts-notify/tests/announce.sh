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

# --- announce_body -----------------------------------------------------------
body="$(TTS_NOTIFY_PRESET='' TTS_NOTIFY_CUE=true announce_body "本文" "claude-stop" "Claude · hailer")"
assert_json "body: preset 無し" "$body" \
  '.text == "本文" and .task == "claude-stop" and .cue == true
   and .source.app == "claude-code" and .source.label == "Claude · hailer"
   and (has("preset") | not)'

body="$(TTS_NOTIFY_PRESET=sophie TTS_NOTIFY_CUE=false announce_body "本文" "claude-notification" "Claude · hailer/impl-42")"
assert_json "body: preset 有り" "$body" \
  '.preset == "sophie" and .cue == false and .task == "claude-notification"
   and .source.app == "claude-code" and .source.label == "Claude · hailer/impl-42"'

if [ "$failures" -ne 0 ]; then
  printf '%s failure(s)\n' "$failures"
  exit 1
fi
printf 'all passed\n'
