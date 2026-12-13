#!/usr/bin/env bash
#
# Orca のワーカーが残したワークツリーとブランチを、取り込み済みのときだけ片付ける。
#   残す（exit 3）: ワークツリーに未コミットの変更（未追跡を含む）がある
#                   ブランチが origin の既定ブランチの祖先でなく、MERGED の PR も無い
#   消す（exit 0）: ワークツリー（Orca の登録ごと。orca が失敗したら git だけで）と
#                   ローカル・リモートのブランチ
# 対象が無ければ何もせず exit 0（冪等）。実施した内容と残す理由を 1 行ずつ出力する。
#
# 使い方: cleanup.sh ROOT BRANCH
#   ROOT: リポジトリのルート  BRANCH: ワーカーのブランチ（refs/heads/ を除いた名前）
set -euo pipefail

usage() { echo "usage: cleanup.sh ROOT BRANCH" >&2; exit 2; }
[ "$#" -eq 2 ] && [ -n "$2" ] || usage
ROOT=$1 BRANCH=$2

keep() { echo "残す: $1"; exit 3; }

git -C "$ROOT" fetch --quiet --prune origin
DEFAULT=$(git -C "$ROOT" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null) || {
  git -C "$ROOT" remote set-head origin --auto >/dev/null
  DEFAULT=$(git -C "$ROOT" symbolic-ref --short refs/remotes/origin/HEAD)
}
[ "origin/$BRANCH" != "$DEFAULT" ] || usage

git -C "$ROOT" worktree prune
WT=$(git -C "$ROOT" worktree list --porcelain |
  awk -v b="refs/heads/$BRANCH" '/^worktree /{w=substr($0,10)} $0 == "branch " b {print w}')
REFS=()
git -C "$ROOT" show-ref --verify --quiet "refs/heads/$BRANCH" && REFS+=("refs/heads/$BRANCH")
git -C "$ROOT" show-ref --verify --quiet "refs/remotes/origin/$BRANCH" && REFS+=("refs/remotes/origin/$BRANCH")
[ -n "$WT" ] || [ "${#REFS[@]}" -gt 0 ] || exit 0

MAIN=$(git -C "$ROOT" worktree list --porcelain | awk '/^worktree /{print substr($0,10); exit}')
[ "$WT" != "$MAIN" ] || keep "メインのワークツリーで使われている ($WT)"
[ -z "$WT" ] || [ -z "$(git -C "$WT" status --porcelain)" ] || keep "未コミットの変更がある ($WT)"

integrated() {
  local ref merged
  merged=$(cd "$ROOT" && gh pr list --head "$BRANCH" --state merged --json number --jq length 2>/dev/null) || merged=0
  [ "${merged:-0}" -gt 0 ] && return 0
  for ref in "${REFS[@]}"; do
    git -C "$ROOT" merge-base --is-ancestor "$ref" "$DEFAULT" || return 1
  done
}
integrated || keep "$DEFAULT に取り込まれていない（MERGED の PR も無い）"

if [ -n "$WT" ]; then
  if orca worktree rm --worktree "path:$WT" --force --json >/dev/null 2>&1; then
    # orca は削除を非同期で仕上げる（removing: true）ため、git から消えるまで最大 10 秒待つ
    for _ in $(seq 20); do
      git -C "$ROOT" worktree prune
      grep -qxF "worktree $WT" <<<"$(git -C "$ROOT" worktree list --porcelain)" || break
      sleep 0.5
    done
  else
    git -C "$ROOT" worktree remove --force "$WT"
  fi
  echo "ワークツリーを削除: $WT"
fi

# orca がワークツリーと一緒にブランチを消すことがあるため、消えていれば何もしない
if git -C "$ROOT" show-ref --verify --quiet "refs/heads/$BRANCH"; then
  git -C "$ROOT" branch -D "$BRANCH" >/dev/null
  echo "ローカルブランチを削除: $BRANCH"
fi
if [ -n "$(git -C "$ROOT" ls-remote --heads origin "refs/heads/$BRANCH")" ]; then
  git -C "$ROOT" push --quiet origin --delete "$BRANCH"
  echo "リモートブランチを削除: $BRANCH"
fi
