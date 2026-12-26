# shellcheck shell=bash
#
# spira/tests/*.sh が読み込む共通処理。一時ディレクトリ・検査・gh のスタブ・一時のリポジトリを用意する。
# 実在のリポジトリ・リモート・gh には触れない。

# shellcheck disable=SC2034 # 各テストが使う
SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../scripts" && pwd)"
failures=0

work="$(mktemp -d "${TMPDIR:-/tmp}/spira-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

assert_eq() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

# assert_has <名前> <含むべき文字列> <全体>
assert_has() {
  case $3 in
    *"$2"*) printf 'ok   %s\n' "$1" ;;
    *)
      printf 'FAIL %s\n  含むべき: %s\n  全体:     %s\n' "$1" "$2" "$3"
      failures=$((failures + 1))
      ;;
  esac
}

finish() {
  if [ "$failures" -ne 0 ]; then
    printf '%s failure(s)\n' "$failures"
    exit 1
  fi
  printf 'all passed\n'
}

# --- gh のスタブ -------------------------------------------------------------
# 応答は $GH_DIR のファイルに置き、--jq の式は本物の jq で当てる。
#   repo.json / issue-<N>.json / escalated.json / pr-<open|merged>-<head>.json
# $GH_DIR/fail に「pr list」のように書いた呼び出しは失敗する。呼び出しは $GH_DIR/log に残る。
# $GH_DIR/hook があれば呼び出しのたびに実行する（判定の途中で状態が変わる場合を作る）。
mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -eu
echo "$*" >>"$GH_DIR/log"
if [ -f "$GH_DIR/fail" ] && grep -qxF "$1 $2" "$GH_DIR/fail"; then
  echo "gh: 失敗（スタブ）" >&2
  exit 1
fi
[ ! -x "$GH_DIR/hook" ] || "$GH_DIR/hook"
cmd="$1 $2" target=${3:-} jq_expr=. head='' state='' label=''
while [ "$#" -gt 0 ]; do
  case $1 in
    --jq) jq_expr=$2 ;;
    --head) head=$2 ;;
    --state) state=$2 ;;
    --label) label=$2 ;;
  esac
  shift
done
case $cmd in
  "repo view") file=repo.json ;;
  "issue view") file="issue-$target.json" ;;
  "issue list") file="$label.json" ;;
  "pr list") file="pr-$state-$head.json" ;;
  "pr close") exit 0 ;;
  *) echo "gh: 想定外の呼び出し: $cmd" >&2; exit 1 ;;
esac
case $cmd in *list) [ -f "$GH_DIR/$file" ] || echo '[]' >"$GH_DIR/$file" ;; esac
jq -r "$jq_expr" "$GH_DIR/$file"
STUB
chmod +x "$work/bin/gh"
PATH="$work/bin:$PATH"

# new_gh <名前>: 空の応答を用意する
new_gh() {
  export GH_DIR="$work/$1/gh"
  mkdir -p "$GH_DIR"
  echo '{"defaultBranchRef":{"name":"main"}}' >"$GH_DIR/repo.json"
}

# --- 一時のリポジトリ ----------------------------------------------------------
# new_repo <名前>: origin（bare）と本体のチェックアウト $ROOT を作る。ワークツリーは $WT/ に置く
new_repo() {
  new_gh "$1"
  ORIGIN="$work/$1/origin.git" ROOT="$work/$1/root" WT="$work/$1/wt"
  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$ROOT"
  git -C "$ROOT" remote add origin "$ORIGIN"
  printf '.tmp-ignored\n' >"$ROOT/.gitignore"
  git -C "$ROOT" add .gitignore
  git -C "$ROOT" commit -q -m init
  git -C "$ROOT" push -q -u origin main
}

# commit_file <ワークツリー> <ファイル名>
commit_file() {
  echo "$2" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$2"
}

# add_line <ブランチ>: ブランチのワークツリー $WT/<ブランチ> を作り、1 コミットして push する
add_line() {
  git -C "$ROOT" worktree add -q -b "$1" "$WT/$1" main
  commit_file "$WT/$1" "work-${1//\//-}"
  git -C "$WT/$1" push -q origin "$1"
}

# squash_merge <ブランチ>: 今の先端を main にスカッシュマージし、MERGED の PR として応答に載せる
squash_merge() {
  git -C "$ROOT" merge -q --squash "$1" >/dev/null
  git -C "$ROOT" commit -q -m "squash $1"
  git -C "$ROOT" push -q origin main
  printf '[{"headRefOid":"%s"}]\n' "$(git -C "$ROOT" rev-parse "$1")" >"$GH_DIR/pr-merged-$1.json"
}

# leftovers <ブランチ>: 残っているものを「worktree local remote」の形で出す（無ければ空）
leftovers() {
  local out=''
  [ -d "$WT/$1" ] && out="$out worktree"
  git -C "$ROOT" show-ref --verify --quiet "refs/heads/$1" && out="$out local"
  git -C "$ORIGIN" show-ref --verify --quiet "refs/heads/$1" && out="$out remote"
  printf '%s' "${out# }"
}
