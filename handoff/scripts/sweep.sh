#!/usr/bin/env bash
#
# 台帳に残ったワーカー（status が cleaned でないもの）を Orca から読み直し、
# handoff の見張りと同じ条件で片付けて台帳を更新する。
#   outcome succeeded        : 未 release なら worker-release してから cleanup.sh
#                              0 → cleaned、3 → 残す理由で kept、他 → 片付けの失敗で kept
#   outcome failed           : kept（片付けない）
#   outcome null・exited     : kept（worker_done を送らずに止まった）
#   outcome null・live / unverifiable : 走行中。台帳を変えない
#   dispatch_not_found       : kept
#   Orca から読めない         : 台帳を変えず、今の状態と応答を出す
# 1 ワーカー 1 行で <dispatch>\t<cleaned|kept|running>\t<branch>\t<worktree>\t<reason> を出す。
# 終了コードは判定によらず 0（台帳が無ければ何も出さない）。
#
# 使い方: sweep.sh
set -euo pipefail

[ "$#" -eq 0 ] || { echo "usage: sweep.sh" >&2; exit 2; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR="${XDG_STATE_HOME:-$HOME/.local/state}/handoff/workers"

# emit <状態> <理由> : 1 行出す
emit() { printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$1" "$branch" "$worktree" "$2"; }

# report <状態> <理由> : 台帳を更新（running は変えない）して 1 行出す
report() {
  [ "$1" = running ] || "$HERE/ledger.sh" set "$id" "$1" "$2"
  emit "$1" "$2"
}

# clean : release してから cleanup.sh を呼び、結果で台帳を更新する
clean() {
  local out code=0
  [ "$released" = released ] ||
    orca orchestration worker-release --dispatch "$id" --json >/dev/null 2>&1 || true
  out=$("$HERE/cleanup.sh" "$root" "$branch" 2>&1) || code=$?
  case $code in
    0) report cleaned "" ;;
    3) report kept "$(sed -n 's/^残す: //p' <<<"$out" | tail -n 1)" ;;
    *) report kept "片付けに失敗した: $(grep . <<<"$out" | tail -n 1)" ;;
  esac
}

# fields <jq の式> : 標準入力の JSON から式の配列を US（\x1f）区切りの 1 行で出す（空の項目を詰めないため）
fields() { jq -r "$1 | map(. // \"\" | tostring) | join(\"\u001f\")" 2>/dev/null || echo; }

shopt -s nullglob
for file in "$DIR"/*.json; do
  IFS=$'\x1f' read -r id status root worktree branch <<<"$(
    fields '[.dispatch, .status, .root, .worktree, .branch]' <"$file")"
  [ "$status" != cleaned ] || continue

  show=$(orca orchestration worker-show --dispatch "$id" --json 2>/dev/null) || true
  IFS=$'\x1f' read -r error message outcome verdict released <<<"$(
    fields '[.error.code, .error.message, .result.projection.outcome,
             .result.projection.liveness.verdict, .result.terminalResource.releaseState]' <<<"$show")"

  case "$error:$outcome:$verdict" in
    dispatch_not_found:*) report kept "Orca に Dispatch が無い" ;;
    :succeeded:*) clean ;;
    :failed:*) report kept "ワーカーが failed で終わった" ;;
    ::exited) report kept "ワーカーが worker_done を送らずに止まった" ;;
    ::live | ::unverifiable) report running "" ;;
    *) emit "$status" "Orca から読めない: ${message:-$(grep . <<<"${show:-応答なし}" | head -n 1)}" ;;
  esac
done
