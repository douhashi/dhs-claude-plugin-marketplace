#!/usr/bin/env bash
#
# scripts/cleanup.sh と scripts/ledger.sh のテスト。
#
#   bash handoff/tests/cleanup.sh
#
# 一時ディレクトリに bare の origin とその clone を作り、PATH の先頭に stub の
# orca（常に失敗し、git だけで片付けさせる）と gh（HANDOFF_TEST_MERGED の件数を
# MERGED の PR 数として返す）を置いて、片付けの条件と台帳の中身を検査する。
# 失敗が 1 件でもあれば非 0 で終了する。
#
# stub の本文と jq の式の $変数 はシェルで展開しない
# shellcheck disable=SC2016
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLEANUP="$HERE/../scripts/cleanup.sh"
LEDGER="$HERE/../scripts/ledger.sh"

failures=0

pass() { printf 'ok   %s\n' "$1"; }
fail() {
  printf 'FAIL %s\n' "$1"
  failures=$((failures + 1))
}

assert_eq() {
  if [ "$2" = "$3" ]; then
    pass "$1"
  else
    fail "$1"
    printf '  expected: %s\n  actual:   %s\n' "$2" "$3"
  fi
}

# assert_true <名前> <コマンド...>
assert_true() {
  local name=$1
  shift
  if "$@"; then pass "$name"; else fail "$name"; fi
}

# assert_false <名前> <コマンド...>
assert_false() {
  local name=$1
  shift
  if "$@"; then fail "$name"; else pass "$name"; fi
}

# assert_json <名前> <ファイル> <jq の式> [jq の引数...]
assert_json() {
  local name=$1 file=$2 expr=$3
  shift 3
  if jq -e "$@" "$expr" "$file" >/dev/null 2>&1; then
    pass "$name"
  else
    fail "$name"
    printf '  file: %s\n  expr: %s\n' "$(cat "$file" 2>/dev/null)" "$expr"
  fi
}

work="$(mktemp -d "${TMPDIR:-/tmp}/handoff-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

# --- stub ---------------------------------------------------------------------
mkdir -p "$work/bin"
printf '#!/usr/bin/env bash\nexit 1\n' >"$work/bin/orca"
printf '#!/usr/bin/env bash\necho "${HANDOFF_TEST_MERGED:-0}"\n' >"$work/bin/gh"
chmod +x "$work/bin/orca" "$work/bin/gh"
export PATH="$work/bin:$PATH"

# --- リポジトリ ------------------------------------------------------------------
origin="$work/origin.git"
git init -q --bare -b main "$origin"
git clone -q "$origin" "$work/seed" 2>/dev/null
git -C "$work/seed" commit -q --allow-empty -m init
git -C "$work/seed" push -q origin main
root="$work/root"
git clone -q "$origin" "$root"

has_worktree() { git -C "$root" worktree list --porcelain | grep -qxF "worktree $1"; }
has_local() { git -C "$root" show-ref --verify --quiet "refs/heads/$1"; }
has_remote() { [ -n "$(git -C "$root" ls-remote --heads origin "$1")" ]; }

# new_branch <ブランチ> : ワークツリーを作り、コミットを 1 つ積んで push する
new_branch() {
  git -C "$root" worktree add -q -b "$1" "$work/$1" origin/main
  git -C "$work/$1" commit -q --allow-empty -m "$1"
  git -C "$work/$1" push -q origin "$1"
}

# run_cleanup <ブランチ> : 出力を $out、終了コードを $code に入れる
run_cleanup() {
  out="$(bash "$CLEANUP" "$root" "$1" 2>&1)"
  code=$?
}

# --- 未コミットの変更がある ---------------------------------------------------------
git -C "$root" worktree add -q -b dirty "$work/dirty" origin/main
echo x >"$work/dirty/untracked.txt"
run_cleanup dirty
assert_eq "未コミット: exit 3" 3 "$code"
assert_true "未コミット: 理由を出す" grep -q '^残す: 未コミットの変更' <<<"$out"
assert_true "未コミット: ワークツリーを残す" has_worktree "$work/dirty"
assert_true "未コミット: ローカルブランチを残す" has_local dirty

# --- 取り込まれていない -------------------------------------------------------------
new_branch open
HANDOFF_TEST_MERGED=0 run_cleanup open
assert_eq "未取り込み: exit 3" 3 "$code"
assert_true "未取り込み: 理由を出す" grep -q '^残す: .*取り込まれていない' <<<"$out"
assert_true "未取り込み: ワークツリーを残す" has_worktree "$work/open"
assert_true "未取り込み: ローカルブランチを残す" has_local open
assert_true "未取り込み: リモートブランチを残す" has_remote open

# --- 既定ブランチに取り込み済み -----------------------------------------------------------
new_branch merged
git -C "$work/seed" pull -q origin merged
git -C "$work/seed" push -q origin main
HANDOFF_TEST_MERGED=0 run_cleanup merged
assert_eq "取り込み済み: exit 0" 0 "$code"
assert_false "取り込み済み: ワークツリーを消す" has_worktree "$work/merged"
assert_false "取り込み済み: ローカルブランチを消す" has_local merged
assert_false "取り込み済み: リモートブランチを消す" has_remote merged
assert_true "取り込み済み: 削除を出力する" grep -q '^リモートブランチを削除: merged$' <<<"$out"

run_cleanup merged
assert_eq "2 回目: exit 0" 0 "$code"
assert_eq "2 回目: 何もしない" "" "$out"

# --- PR が MERGED（スカッシュで既定ブランチとの祖先関係が無い） -------------------------------
new_branch squashed
HANDOFF_TEST_MERGED=1 run_cleanup squashed
assert_eq "PR MERGED: exit 0" 0 "$code"
assert_false "PR MERGED: ワークツリーを消す" has_worktree "$work/squashed"
assert_false "PR MERGED: ローカルブランチを消す" has_local squashed
assert_false "PR MERGED: リモートブランチを消す" has_remote squashed

# --- 台帳 ---------------------------------------------------------------------------
export XDG_STATE_HOME="$work/state"
entry="$XDG_STATE_HOME/handoff/workers/ctx_1.json"

bash "$LEDGER" add ctx_1 run_1 "$root" "$work/open" open
assert_json "台帳 add: 項目を書く" "$entry" \
  '.dispatch == "ctx_1" and .run == "run_1" and .root == $r and .worktree == $w
   and .branch == "open" and .status == "running" and .reason == ""
   and (.started_at | length > 0) and .started_at == .updated_at' \
  --arg r "$root" --arg w "$work/open"

started="$(jq -r .started_at "$entry")"
sleep 1
bash "$LEDGER" set ctx_1 kept "PR が MERGED でない"
assert_json "台帳 set: 状態と理由を書き換える" "$entry" \
  '.status == "kept" and .reason == "PR が MERGED でない" and .branch == "open"'
assert_eq "台帳 set: started_at は変えない" "$started" "$(jq -r .started_at "$entry")"
assert_false "台帳 set: updated_at を進める" [ "$started" = "$(jq -r .updated_at "$entry")" ]
assert_eq "台帳: 一時ファイルを残さない" "ctx_1.json" "$(ls -A "$XDG_STATE_HOME/handoff/workers")"

assert_false "台帳 set: 不正な状態を拒む" bash "$LEDGER" set ctx_1 finished 2>/dev/null
assert_false "台帳 add: / を含む ID を拒む" bash "$LEDGER" add ../x run_1 "$root" "$work/open" open 2>/dev/null
assert_false "台帳 set: 無い ID を拒む" bash "$LEDGER" set ctx_none cleaned 2>/dev/null

if [ "$failures" -ne 0 ]; then
  printf '%s failure(s)\n' "$failures"
  exit 1
fi
printf 'all passed\n'
