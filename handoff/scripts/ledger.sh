#!/usr/bin/env bash
#
# handoff が起動したワーカーの台帳を書く。1 ワーカー 1 ファイルで、
#   ${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers/<Dispatch ID>.json
# に dispatch・run・root・worktree・branch・status・reason・started_at・updated_at を置く。
# 書き手は見張るセッションと sweep.sh で、同じディレクトリの一時ファイルに書いてから mv で置き換える（ロック不要）。
#
# 使い方:
#   ledger.sh add DISPATCH RUN ROOT WORKTREE BRANCH   status=running で新しく書く
#   ledger.sh set DISPATCH STATUS [REASON]            status（running / kept / cleaned）と reason を書き換える
# jq の式の $変数 はシェルで展開しない
# shellcheck disable=SC2016
set -euo pipefail

usage() {
  echo "usage: ledger.sh add DISPATCH RUN ROOT WORKTREE BRANCH | ledger.sh set DISPATCH STATUS [REASON]" >&2
  exit 2
}
[ "$#" -ge 2 ] || usage
CMD=$1 ID=$2
case $ID in '' | *[!A-Za-z0-9_-]*) usage ;; esac

DIR="${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers"
FILE="$DIR/$ID.json"
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# write <jq の式> [jq の引数...] : 結果を一時ファイルに書いてから FILE を置き換える
write() {
  local tmp
  mkdir -p "$DIR"
  tmp=$(mktemp "$DIR/.$ID.XXXXXX")
  if jq "$@" >"$tmp"; then
    mv "$tmp" "$FILE"
  else
    rm -f "$tmp"
    exit 1
  fi
}

case $CMD in
  add)
    [ "$#" -eq 6 ] || usage
    write -n --arg d "$ID" --arg r "$3" --arg root "$4" --arg w "$5" --arg b "$6" --arg now "$NOW" \
      '{dispatch: $d, run: $r, root: $root, worktree: $w, branch: $b,
        status: "running", reason: "", started_at: $now, updated_at: $now}'
    ;;
  set)
    [ "$#" -eq 3 ] || [ "$#" -eq 4 ] || usage
    case $3 in running | kept | cleaned) ;; *) usage ;; esac
    [ -f "$FILE" ] || { echo "ledger.sh: no entry: $ID" >&2; exit 1; }
    write --arg s "$3" --arg reason "${4:-}" --arg now "$NOW" \
      '.status = $s | .reason = $reason | .updated_at = $now' "$FILE"
    ;;
  *) usage ;;
esac
