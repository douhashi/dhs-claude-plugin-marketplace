#!/usr/bin/env bash
#
# scripts/line-status.sh のテスト。
#
#   bash spira/tests/line-status.sh
#
set -u
# shellcheck source=spira/tests/lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

T=2026-01-02T03:04:05Z
tab=$'\t'
export LINE_STATUS_INTERVAL=1

# new_lines <名前> <Issue 番号...>: 走行中のライン（Issue は OPEN）を用意する
new_lines() {
  new_gh "$1"
  DIR="$work/$1/lines"
  mkdir -p "$DIR"
  shift
  local n
  for n; do
    : >"$DIR/$n.thread"
    issue "$n" OPEN
  done
}
issue() { printf '{"state":"%s","updatedAt":"%s"}\n' "$2" "$T" >"$GH_DIR/issue-$1.json"; }
# pr <Issue 番号> <statusCheckRollup の JSON>
pr() { printf '[{"headRefOid":"abc%s","statusCheckRollup":%s}]\n' "$1" "$2" >"$GH_DIR/pr-open-impl-$1.json"; }
run() { "$SCRIPTS/line-status.sh" u/app "$DIR" "$@"; }

# --- 状態 ---------------------------------------------------------------------
new_lines open 7
assert_eq "open: PR 無し" "7${tab}open${tab}$T/-" "$(run)"
pr 7 '[{"status":"COMPLETED","conclusion":"SUCCESS"},{"state":"SUCCESS"}]'
assert_eq "open: チェックがすべて済んだ PR" "7${tab}open${tab}$T/abc7" "$(run)"
pr 7 '[]'
assert_eq "open: チェックの無い PR" "7${tab}open${tab}$T/abc7" "$(run)"
pr 7 '[{"status":"COMPLETED"},{"status":"IN_PROGRESS"}]'
assert_eq "ci: 未完了のチェック" "7${tab}ci${tab}$T/abc7" "$(run)"
pr 7 '[{"state":"PENDING"}]'
assert_eq "ci: 未完了のステータス" "7${tab}ci${tab}$T/abc7" "$(run)"

echo '[{"number":9,"title":"fix: #7 の CI 失敗を解消する"}]' >"$GH_DIR/escalated.json"
assert_eq "escalated: ci より先" "7${tab}escalated${tab}-" "$(run)"
issue 7 CLOSED
assert_eq "closed: escalated より先" "7${tab}closed${tab}-" "$(run)"
: >"$DIR/7.blocked.md"
assert_eq "blocked: closed より先" "7${tab}blocked${tab}-" "$(run)"

new_lines other-escalated 7
echo '[{"number":9,"title":"fix: #17 の CI 失敗を解消する"},{"number":8,"title":"fix: #70 の CI 失敗を解消する"}]' >"$GH_DIR/escalated.json"
assert_eq "別の Issue の escalated に当たらない" "7${tab}open${tab}$T/-" "$(run)"

for call in "issue view" "issue list" "pr list"; do
  new_lines "fail-${call// /-}" 7
  echo "$call" >"$GH_DIR/fail"
  assert_eq "unknown: gh $call の失敗" "7${tab}unknown${tab}-" "$(run 2>/dev/null)"
done

new_lines targets 7 8
: >"$DIR/8.done"
: >"$DIR/9.done"
mkdir "$DIR/archive"
: >"$DIR/archive/6-202601020304.thread"
assert_eq "対象は .thread があり .done の無いラインだけ" "7${tab}open${tab}$T/-" "$(run)"
new_lines none
assert_eq "対象が無ければ何も出さない" "" "$(run)"

# --- --wait -------------------------------------------------------------------
new_lines wait-closed 7 8
issue 8 CLOSED
start=$SECONDS
assert_eq "--wait: 終わったラインがあれば全ラインを出す" "7${tab}open${tab}$T/-
8${tab}closed${tab}-" "$(run --wait 30)"
assert_eq "--wait: 終わったラインがあればすぐ返る" yes "$([ $((SECONDS - start)) -lt 5 ] && echo yes)"

new_lines wait-timeout 7
start=$SECONDS
assert_eq "--wait: 時間切れなら今の状態を出す" "7${tab}open${tab}$T/-" "$(run --wait 2)"
assert_eq "--wait: 時間切れまで待つ" yes "$([ $((SECONDS - start)) -ge 2 ] && echo yes)"

new_lines wait-unknown 7
echo "issue view" >"$GH_DIR/fail"
start=$SECONDS
assert_eq "--wait: unknown では返らない" "7${tab}unknown${tab}-" "$(run --wait 2 2>/dev/null)"
assert_eq "--wait: unknown でも時間切れまで待つ" yes "$([ $((SECONDS - start)) -ge 2 ] && echo yes)"

new_lines wait-added 7
(
  sleep 1
  issue 8 CLOSED
  : >"$DIR/8.thread"
) &
start=$SECONDS
assert_has "--wait: 後から足したラインも見る" "8${tab}closed" "$(run --wait 30)"
assert_eq "--wait: 後から足したラインで返る" yes "$([ $((SECONDS - start)) -lt 10 ] && echo yes)"
wait

# --- 引数 ---------------------------------------------------------------------
"$SCRIPTS/line-status.sh" u/app >/dev/null 2>&1
assert_eq "引数の不足は 2" 2 "$?"
run --wait x >/dev/null 2>&1
assert_eq "--wait の値が数でなければ 2" 2 "$?"

finish
