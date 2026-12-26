#!/usr/bin/env bash
#
# 完了したライン（Issue N）が残したワークツリーとローカル・リモートのブランチ impl-N（完全一致）を片付ける。
# 次のどれかに当たれば何も消さず、理由を 1 行出して終了コード 3 で終える。
#   - ワークツリーに未コミットの変更か未追跡のファイルがある（未追跡の .tmp/ は除く）
#   - 既定ブランチにもマージ済みの PR（head が impl-N）の先端にも含まれないコミットがある
#   - 本体のチェックアウトで出ている、または WORKTREE に別のブランチが出ている
#   - 判定に要る情報を取得できない
# 対象が無ければ何もしない（冪等）。実施した内容を 1 行ずつ出力する。
#
# 使い方: finish-line.sh ROOT REPO N [WORKTREE]
#   ROOT: リポジトリのルート  REPO: OWNER/NAME  N: Issue 番号
#   WORKTREE: ラインのワークツリー。ブランチが先に消えて detached になっていても片付ける
set -euo pipefail

usage() { echo "usage: finish-line.sh ROOT REPO N [WORKTREE]" >&2; exit 2; }
[ "$#" -eq 3 ] || [ "$#" -eq 4 ] || usage
ROOT=$1 REPO=$2 N=$3 GIVEN=${4:-}
case $N in '' | *[!0-9]*) usage ;; esac
B="impl-$N"
if [ -d "$GIVEN" ]; then GIVEN=$(cd "$GIVEN" && pwd -P); fi

keep() { echo "残した（$B）: $1"; exit 3; }

# --- 対象 ---------------------------------------------------------------------
git -C "$ROOT" worktree prune
# 「パス<TAB>ブランチの ref（detached なら空）」。1 行目が本体
LIST=$(git -C "$ROOT" worktree list --porcelain | awk '
  /^worktree /{ if (w != "") print w "\t" b; w = substr($0, 10); b = "" }
  /^branch /{ b = $2 }
  END { print w "\t" b }')
MAIN=${LIST%%$'\t'*}
WTS=''
while IFS=$'\t' read -r W REF; do
  [ "$REF" = "refs/heads/$B" ] || [ "$W" = "$GIVEN" ] || continue
  [ "$W" != "$MAIN" ] || keep "本体のチェックアウトにある: $W"
  [ -z "$REF" ] || [ "$REF" = "refs/heads/$B" ] || keep "ワークツリーに別のブランチ ${REF#refs/heads/} が出ている: $W"
  WTS+="$W"$'\n'
done <<<"$LIST"
LOCAL=$(git -C "$ROOT" rev-parse --verify --quiet "refs/heads/$B" || true)
REMOTE=$(git -C "$ROOT" ls-remote origin "refs/heads/$B") || keep "リモートのブランチを取得できない"
REMOTE=${REMOTE%%$'\t'*}
[ -n "$WTS$LOCAL$REMOTE" ] || exit 0

# --- 判定（消すのはすべて確かめてから） ---------------------------------------
TIPS="$LOCAL $REMOTE"
while IFS= read -r W; do
  [ -n "$W" ] || continue
  DIRTY=$(git -C "$W" -c core.quotePath=false status --porcelain --untracked-files=normal) || keep "変更の有無を取得できない: $W"
  if grep -qvE '^(\?\? "?\.tmp/|$)' <<<"$DIRTY"; then keep "未コミットの変更か未追跡のファイルがある: $W"; fi
  TIPS+=" $(git -C "$W" rev-parse HEAD)"
done <<<"$WTS"

DEF=$(gh repo view "$REPO" --json defaultBranchRef --jq .defaultBranchRef.name) || keep "既定ブランチの名前を取得できない"
MERGED=$(gh pr list --repo "$REPO" --head "$B" --state merged --json headRefOid --jq '.[].headRefOid') ||
  keep "マージ済みの PR を取得できない"
git -C "$ROOT" fetch --quiet origin "+refs/heads/$DEF:refs/remotes/origin/$DEF" ${REMOTE:+"refs/heads/$B"} ||
  keep "既定ブランチを取得できない"
for OID in $MERGED; do
  # PR の先端がリモートで進んだままローカルに無いことがある
  git -C "$ROOT" cat-file -e "$OID^{commit}" 2>/dev/null || git -C "$ROOT" fetch --quiet origin "$OID" ||
    keep "マージ済みの PR の先端を取得できない: $OID"
done
# shellcheck disable=SC2086 # SHA を空白区切りで渡す
COUNT=$(git -C "$ROOT" rev-list --count $TIPS --not "refs/remotes/origin/$DEF" $MERGED) || keep "コミットを照合できない"
[ "$COUNT" -eq 0 ] || keep "未マージのコミットが $COUNT 件ある"

# --- 片付け -------------------------------------------------------------------
while IFS= read -r W; do
  [ -n "$W" ] || continue
  git -C "$ROOT" worktree remove --force "$W" || keep "ワークツリーを削除できない: $W"
  echo "ワークツリーを削除: $W"
done <<<"$WTS"

if [ -n "$LOCAL" ]; then
  git -C "$ROOT" branch -D "$B" >/dev/null || keep "ローカルブランチを削除できない"
  echo "ローカルブランチを削除: $B"
fi

if [ -n "$REMOTE" ]; then
  git -C "$ROOT" push --quiet --force-with-lease="refs/heads/$B:$REMOTE" origin ":refs/heads/$B" ||
    keep "リモートブランチを削除できない（確かめた後に進んだ可能性がある）"
  echo "リモートブランチを削除: $B"
fi
