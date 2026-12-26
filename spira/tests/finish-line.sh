#!/usr/bin/env bash
#
# scripts/finish-line.sh のテスト。
#
#   bash spira/tests/finish-line.sh
#
# 一時の bare リポジトリを origin にして、消すとき・残すときを検査する。失敗が 1 件でもあれば非 0 で終了する。
#
set -u
# shellcheck source=spira/tests/lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ALL="worktree local remote"

# run [WORKTREE]: Issue 7 を片付け、出力を $out、終了コードを $code に入れる
run() {
  out=$("$SCRIPTS/finish-line.sh" "$ROOT" u/app 7 "$@" 2>&1)
  code=$?
}

# assert_kept <名前> <理由の一部> [残っているもの]
assert_kept() {
  assert_eq "$1: 終了コード 3" 3 "$code"
  assert_has "$1: 理由を出す" "$2" "$out"
  assert_eq "$1: 何も消さない" "${3-$ALL}" "$(leftovers impl-7)"
}

# --- 消す ---------------------------------------------------------------------
new_repo squash
add_line impl-7
squash_merge impl-7
add_line impl-70
add_line x/impl-7
run
assert_eq "スカッシュマージ: 終了コード 0" 0 "$code"
assert_eq "スカッシュマージ: ワークツリーと両方のブランチが消える" "" "$(leftovers impl-7)"
assert_eq "impl-70 に触れない" "$ALL" "$(leftovers impl-70)"
assert_eq "x/impl-7 に触れない" "$ALL" "$(leftovers x/impl-7)"
echo "repo view" >"$GH_DIR/fail"
run
assert_eq "2 回目: 終了コード 0（gh を呼ばない）" 0 "$code"
assert_eq "2 回目: 何も出さない" "" "$out"
assert_eq "2 回目: x/impl-7 に触れない" "$ALL" "$(leftovers x/impl-7)"

new_repo spira-tmp
add_line impl-7
squash_merge impl-7
mkdir -p "$WT/impl-7/.tmp"
echo x >"$WT/impl-7/.tmp/a b"
run
assert_eq ".tmp/ の未追跡のファイルは妨げにしない" "" "$(leftovers impl-7)"

new_repo missing-dir
add_line impl-7
squash_merge impl-7
rm -rf "$WT/impl-7"
run
assert_eq "ディレクトリが先に消えたワークツリー: ブランチが消える" "" "$(leftovers impl-7)"

new_repo merged-into-main
git -C "$ROOT" worktree add -q -b impl-7 "$WT/impl-7" main
run
assert_eq "コミットの無いライン: 消える" "" "$(leftovers impl-7)"

# gh pr update-branch などで PR の先端がリモートで進み、ローカルにはその先端が無い
new_repo behind-pr
add_line impl-7
git clone -q "$ORIGIN" "$work/behind-pr/other"
git -C "$work/behind-pr/other" switch -q impl-7
commit_file "$work/behind-pr/other" ahead
git -C "$work/behind-pr/other" push -q origin impl-7 impl-7:refs/pull/1/head
printf '[{"headRefOid":"%s"}]\n' "$(git -C "$work/behind-pr/other" rev-parse HEAD)" >"$GH_DIR/pr-merged-impl-7.json"
git -C "$ORIGIN" update-ref -d refs/heads/impl-7
run
assert_eq "PR の先端より古いローカル: 消える" "" "$(leftovers impl-7)"

new_repo detached
add_line impl-7
squash_merge impl-7
git -C "$WT/impl-7" switch -q --detach
git -C "$ROOT" branch -q -D impl-7
git -C "$ORIGIN" update-ref -d refs/heads/impl-7
run "$WT/impl-7"
assert_eq "detached の WORKTREE: 消える" "" "$(leftovers impl-7)"
run "$WT/impl-7"
assert_eq "消えた WORKTREE: 何もしない" "0:" "$code:$out"

# --- 残す ---------------------------------------------------------------------
new_repo dirty
add_line impl-7
squash_merge impl-7
echo changed >"$WT/impl-7/.gitignore"
run
assert_kept "未コミットの変更" "未コミット"

new_repo untracked
add_line impl-7
squash_merge impl-7
echo new >"$WT/impl-7/new-file"
run
assert_kept "未追跡のファイル" "未コミット"

new_repo local-commit
add_line impl-7
squash_merge impl-7
commit_file "$WT/impl-7" later
run
assert_kept "ローカルだけの未マージのコミット" "未マージ"

git -C "$ROOT" worktree remove "$WT/impl-7"
run
assert_kept "ワークツリーの無いローカルブランチの未マージのコミット" "未マージ" "local remote"

new_repo remote-commit
add_line impl-7
squash_merge impl-7
git clone -q "$ORIGIN" "$work/remote-commit/other"
git -C "$work/remote-commit/other" switch -q impl-7
commit_file "$work/remote-commit/other" later
git -C "$work/remote-commit/other" push -q origin impl-7
run
assert_kept "リモートだけの未マージのコミット" "未マージ"

# 判定の途中でリモートに別のコミットが push される
new_repo remote-race
add_line impl-7
squash_merge impl-7
git clone -q "$ORIGIN" "$work/remote-race/other"
git -C "$work/remote-race/other" switch -q impl-7
commit_file "$work/remote-race/other" later
printf '#!/bin/sh\nexec git -C "%s" push -q origin impl-7\n' "$work/remote-race/other" >"$GH_DIR/hook"
chmod +x "$GH_DIR/hook"
run
assert_eq "判定の途中で進んだリモート: 終了コード 3" 3 "$code"
assert_eq "判定の途中で進んだリモート: リモートを消さない" "remote" "$(leftovers impl-7)"

new_repo no-pr
add_line impl-7
run
assert_kept "マージされていないライン" "未マージ"

new_repo detached-commit
add_line impl-7
squash_merge impl-7
git -C "$WT/impl-7" switch -q --detach
commit_file "$WT/impl-7" later
run "$WT/impl-7"
assert_kept "detached の HEAD だけにあるコミット" "未マージ"

new_repo other-branch
add_line impl-7
squash_merge impl-7
git -C "$WT/impl-7" switch -q -c other
run "$WT/impl-7"
assert_kept "別のブランチが出ている WORKTREE" "別のブランチ"

new_repo main-checkout
git -C "$ROOT" switch -q -c impl-7
run
assert_kept "本体のチェックアウト" "本体" "local"
git -C "$ROOT" switch -q --detach
run "$ROOT"
assert_kept "detached の本体を WORKTREE に指定" "本体" "local"

for call in "pr list" "repo view"; do
  new_repo "gh-${call// /-}"
  add_line impl-7
  squash_merge impl-7
  echo "$call" >"$GH_DIR/fail"
  run
  assert_kept "gh $call の失敗" "取得できない"
done

new_repo origin-down
add_line impl-7
squash_merge impl-7
git -C "$ROOT" remote set-url origin "$work/none.git"
run
assert_kept "origin の取得の失敗" "取得できない"
git -C "$ROOT" worktree remove "$WT/impl-7"
git -C "$ROOT" branch -q -D impl-7
run
assert_kept "手元に何も無く origin を取得できない" "取得できない" "remote"

finish
