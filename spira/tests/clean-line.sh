#!/usr/bin/env bash
#
# scripts/clean-line.sh のテスト。
#
#   bash spira/tests/clean-line.sh
#
set -u
# shellcheck source=spira/tests/lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

run() {
  out=$("$SCRIPTS/clean-line.sh" "$ROOT" u/app 7 2>&1)
  code=$?
}

new_repo failed
add_line impl-7
echo changed >"$WT/impl-7/.gitignore"
add_line impl-70
add_line x/impl-7
echo changed >"$WT/x/impl-7/.gitignore"
echo '[{"number":12}]' >"$GH_DIR/pr-open-impl-7.json"
run
assert_eq "失敗したライン: 終了コード 0" 0 "$code"
assert_eq "失敗したライン: 作業ごと消える" "" "$(leftovers impl-7)"
assert_has "失敗したライン: Open の PR を閉じる" "pr close 12 " "$(cat "$GH_DIR/log")"
assert_eq "impl-70 に触れない" "worktree local remote" "$(leftovers impl-70)"
assert_eq "x/impl-7 に触れない" "worktree local remote" "$(leftovers x/impl-7)"
assert_eq "x/impl-7 の変更を戻さない" "changed" "$(cat "$WT/x/impl-7/.gitignore")"

echo '[]' >"$GH_DIR/pr-open-impl-7.json"
run
assert_eq "2 回目: 何もしない" "0:" "$code:$out"

finish
