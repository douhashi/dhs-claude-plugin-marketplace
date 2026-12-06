#!/usr/bin/env bash
#
# ほかの自走開発のループが担当している Issue を列挙する。
#   BASE 直下の各ループのディレクトリ（BASE/<ループ名>/state.md）のうち、
#   SLUG 以外（archive は除く）の state.md を読み、次の Issue を出す。
#     line:    「## ライン」表で Issue が入っている行（走行中のライン）
#     blocked: 「## ブロッカー」表で状態が「未解消」の行の Issue（人手対応待ち）
# ほかのループの state.md には書き込まない。ループが 1 つも無ければ何も出さない。
#
# 出力: 1 行 1 件の「<Issue 番号>\t<ループ名>\t<line|blocked>」
# 使い方: claimed-issues.sh BASE SLUG
#   BASE: .tmp/spira-autopilot の絶対パス  SLUG: 自分のループ名
set -euo pipefail

usage() { echo "usage: claimed-issues.sh BASE SLUG" >&2; exit 2; }
[ "$#" -eq 2 ] || usage
BASE=$1 SLUG=$2
[ -d "$BASE" ] || exit 0

for f in "$BASE"/*/state.md; do
  [ -f "$f" ] || continue
  s=$(basename "$(dirname "$f")")
  [ "$s" = "$SLUG" ] && continue
  [ "$s" = "archive" ] && continue
  awk -v slug="$s" '
    /^## / { sec = $0; next }
    sec == "## ライン" && /^\| *L[0-9]+ *\|/ {
      split($0, c, "|")
      if (match(c[3], /[0-9]+/)) print substr(c[3], RSTART, RLENGTH) "\t" slug "\tline"
    }
    sec == "## ブロッカー" && /^\|/ && /未解消/ {
      split($0, c, "|")
      t = c[3]
      while (match(t, /#[0-9]+/)) {
        print substr(t, RSTART + 1, RLENGTH - 1) "\t" slug "\tblocked"
        t = substr(t, RSTART + RLENGTH)
      }
    }
  ' "$f"
done | sort -u -k1,1n -k2,2
