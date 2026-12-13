#!/usr/bin/env bash
#
# scripts/sweep.sh のテスト。
#
#   bash handoff/tests/sweep.sh
#
# 一時ディレクトリに bare の origin とその clone を作り、PATH の先頭に stub の
# orca と gh を置いて、台帳の各状態に対する sweep の判定と台帳の更新を検査する。
#   orca: worker-show は $work/orca/<Dispatch>.json を返す（無ければ dispatch_not_found
#         で exit 1、.ok が false なら exit 1）。worker-release は呼ばれた Dispatch を
#         $work/orca/released に追記する。worktree rm は常に失敗させ、git だけで片付けさせる
#   gh:   $work/merged/<ブランチ> があれば MERGED の PR を 1 件、無ければ 0 件と返す
# 失敗が 1 件でもあれば非 0 で終了する。
#
# stub の本文と jq の式の $変数 はシェルで展開しない
# shellcheck disable=SC2016
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SWEEP="$HERE/../scripts/sweep.sh"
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

work="$(mktemp -d "${TMPDIR:-/tmp}/handoff-sweep-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_STATE_HOME="$work/state"
workers="$XDG_STATE_HOME/handoff/workers"

# --- stub ---------------------------------------------------------------------
mkdir -p "$work/bin" "$work/orca" "$work/merged"
cat >"$work/bin/orca" <<EOF
#!/usr/bin/env bash
dir="$work/orca"
EOF
cat >>"$work/bin/orca" <<'EOF'
case "$1 $2" in
  "orchestration worker-show")
    echo "$4" >>"$dir/shown"
    if [ -f "$dir/$4.json" ]; then
      cat "$dir/$4.json"
      jq -e '.ok' "$dir/$4.json" >/dev/null || exit 1
    else
      echo '{"ok":false,"error":{"code":"dispatch_not_found","message":"not found"}}'
      exit 1
    fi
    ;;
  "orchestration worker-release")
    echo "$4" >>"$dir/released"
    echo '{"ok":true}'
    ;;
  *) exit 1 ;;
esac
EOF
cat >"$work/bin/gh" <<EOF
#!/usr/bin/env bash
dir="$work/merged"
EOF
cat >>"$work/bin/gh" <<'EOF'
while [ "$#" -gt 0 ]; do
  [ "$1" = --head ] && { [ -f "$dir/$2" ] && echo 1 || echo 0; exit 0; }
  shift
done
echo 0
EOF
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

# worker <Dispatch> <ブランチ> : ワークツリーとブランチを作って push し、台帳に running で載せる
worker() {
  git -C "$root" worktree add -q -b "$2" "$work/$2" origin/main
  git -C "$work/$2" commit -q --allow-empty -m "$2"
  git -C "$work/$2" push -q origin "$2"
  bash "$LEDGER" add "$1" run_1 "$root" "$work/$2" "$2"
}

# merge <ブランチ> : origin の main に取り込む
merge() {
  git -C "$work/seed" pull -q --no-rebase --no-edit origin "$1"
  git -C "$work/seed" push -q origin main
}

# show <Dispatch> <outcome（null は JSON の null）> <verdict> [releaseState] : worker-show の応答を置く
show() {
  jq -n --argjson o "$2" --arg v "$3" --arg r "${4:-released}" \
    '{ok: true, result: {projection: {outcome: $o, liveness: {verdict: $v}},
      terminalResource: {releaseState: $r}}}' >"$work/orca/$1.json"
}

# field <Dispatch> <項目> : 台帳の項目を読む
field() { jq -r ".$2" "$workers/$1.json"; }

# line <Dispatch> : sweep の出力からその Dispatch の行を取り出す
line() { awk -F '\t' -v d="$1" '$1 == d' <<<"$out"; }

# col <Dispatch> <列番号> : その Dispatch の行の列を取り出す
col() { line "$1" | cut -f "$2"; }

released() { grep -qxF "$1" "$work/orca/released" 2>/dev/null; }
shown() { grep -qxF "$1" "$work/orca/shown" 2>/dev/null; }

# --- 台帳の用意 -------------------------------------------------------------------
worker ctx_done integrated
merge integrated
show ctx_done '"succeeded"' exited released

worker ctx_retained retained
merge retained
show ctx_retained '"succeeded"' unverifiable retained

worker ctx_open open
show ctx_open '"succeeded"' exited released

worker ctx_late late
bash "$LEDGER" set ctx_late kept "origin/main に取り込まれていない（MERGED の PR も無い）"
touch "$work/merged/late"
show ctx_late '"succeeded"' exited released

worker ctx_failed failed
merge failed
show ctx_failed '"failed"' exited not_requested

worker ctx_exited exited
show ctx_exited null exited not_requested

worker ctx_live live
show ctx_live null live not_requested

worker ctx_unverifiable unverifiable
show ctx_unverifiable null unverifiable not_requested

worker ctx_gone gone

worker ctx_broken broken
show ctx_broken '"succeeded"' exited released
jq --arg r "$work/no-such-root" '.root = $r' "$workers/ctx_broken.json" >"$work/tmp.json"
mv "$work/tmp.json" "$workers/ctx_broken.json"

worker ctx_unreadable unreadable
echo '{"ok":false,"error":{"code":"runtime_unavailable","message":"Orca が応答しない"}}' \
  >"$work/orca/ctx_unreadable.json"

worker ctx_cleaned cleaned
bash "$LEDGER" set ctx_cleaned cleaned
show ctx_cleaned '"succeeded"' exited released

live_updated="$(field ctx_live updated_at)"
sleep 1

# --- 実行 -----------------------------------------------------------------------
out="$(bash "$SWEEP" 2>&1)"
code=$?
assert_eq "終了コード 0" 0 "$code"
assert_eq "cleaned 以外の 1 ワーカー 1 行" 11 "$(grep -c . <<<"$out")"
assert_eq "行は 5 列" "5" "$(awk -F '\t' '{print NF}' <<<"$out" | sort -u)"

# --- 片付け済み -------------------------------------------------------------------
assert_eq "取り込み済み: cleaned を出す" "cleaned" "$(col ctx_done 2)"
assert_eq "取り込み済み: ブランチとワークツリーを出す" "integrated	$work/integrated" "$(col ctx_done 3-4)"
assert_eq "取り込み済み: 台帳を cleaned に" "cleaned" "$(field ctx_done status)"
assert_false "取り込み済み: ワークツリーを消す" has_worktree "$work/integrated"
assert_false "取り込み済み: ローカルブランチを消す" has_local integrated
assert_false "取り込み済み: release 済みなら release しない" released ctx_done

assert_eq "release 前: cleaned を出す" "cleaned" "$(col ctx_retained 2)"
assert_true "release 前: release してから片付ける" released ctx_retained
assert_false "release 前: ワークツリーを消す" has_worktree "$work/retained"

assert_eq "kept の後で取り込み: cleaned を出す" "cleaned" "$(col ctx_late 2)"
assert_eq "kept の後で取り込み: 台帳を cleaned に" "cleaned" "$(field ctx_late status)"
assert_eq "kept の後で取り込み: 理由を空に" "" "$(field ctx_late reason)"
assert_false "kept の後で取り込み: ワークツリーを消す" has_worktree "$work/late"

# --- 残す ---------------------------------------------------------------------------
assert_eq "未取り込み: kept を出す" "kept" "$(col ctx_open 2)"
assert_eq "未取り込み: cleanup.sh の理由を出す" "origin/main に取り込まれていない（MERGED の PR も無い）" "$(col ctx_open 5)"
assert_eq "未取り込み: 台帳に理由を書く" "$(col ctx_open 5)" "$(field ctx_open reason)"
assert_true "未取り込み: ワークツリーを残す" has_worktree "$work/open"

assert_eq "failed: kept を出す" "kept" "$(col ctx_failed 2)"
assert_eq "failed: 理由" "ワーカーが failed で終わった" "$(field ctx_failed reason)"
assert_true "failed: 取り込み済みでもワークツリーを残す" has_worktree "$work/failed"
assert_false "failed: release しない" released ctx_failed

assert_eq "exited: kept を出す" "kept" "$(col ctx_exited 2)"
assert_eq "exited: 理由" "ワーカーが worker_done を送らずに止まった" "$(field ctx_exited reason)"
assert_true "exited: ワークツリーを残す" has_worktree "$work/exited"

assert_eq "Dispatch 無し: kept を出す" "kept" "$(col ctx_gone 2)"
assert_eq "Dispatch 無し: 理由" "Orca に Dispatch が無い" "$(field ctx_gone reason)"
assert_true "Dispatch 無し: ワークツリーを残す" has_worktree "$work/gone"

assert_eq "片付けの失敗: kept を出す" "kept" "$(col ctx_broken 2)"
assert_true "片付けの失敗: 理由" grep -q '^片付けに失敗した: .' <<<"$(field ctx_broken reason)"
assert_true "片付けの失敗: ワークツリーを残す" has_worktree "$work/broken"

# --- 走行中・読めない ---------------------------------------------------------------
assert_eq "live: running を出す" "running" "$(col ctx_live 2)"
assert_eq "live: 台帳を変えない" "running $live_updated" "$(field ctx_live status) $(field ctx_live updated_at)"
assert_true "live: ワークツリーを残す" has_worktree "$work/live"

assert_eq "unverifiable: running を出す" "running" "$(col ctx_unverifiable 2)"
assert_eq "unverifiable: 台帳を変えない" "running" "$(field ctx_unverifiable status)"

assert_eq "Orca から読めない: 台帳の状態のまま出す" "running" "$(col ctx_unreadable 2)"
assert_true "Orca から読めない: 理由に応答を出す" grep -q 'Orca が応答しない' <<<"$(col ctx_unreadable 5)"
assert_eq "Orca から読めない: 台帳を変えない" "running" "$(field ctx_unreadable status)"

# --- cleaned は素通り ---------------------------------------------------------------
assert_eq "cleaned: 出力しない" "" "$(line ctx_cleaned)"
assert_false "cleaned: Orca に問い合わせない" shown ctx_cleaned
assert_true "cleaned: ワークツリーに触れない" has_worktree "$work/cleaned"

# --- 2 回目 -----------------------------------------------------------------------
out="$(bash "$SWEEP" 2>&1)"
assert_eq "2 回目: 片付け済みを出さない" "" "$(line ctx_done)"
assert_eq "2 回目: 残したものは理由を添えて出し直す" "kept" "$(col ctx_open 2)"

# --- 台帳が無い -------------------------------------------------------------------
out="$(XDG_STATE_HOME="$work/empty" bash "$SWEEP" 2>&1)"
code=$?
assert_eq "台帳なし: 終了コード 0" 0 "$code"
assert_eq "台帳なし: 何も出さない" "" "$out"

if [ "$failures" -ne 0 ]; then
  printf '%s failure(s)\n' "$failures"
  exit 1
fi
printf 'all passed\n'
