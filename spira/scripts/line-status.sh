#!/usr/bin/env bash
#
# 走行中のライン（DIR/<N>.thread があり DIR/<N>.done が無い Issue N）の状態を、GitHub とファイルだけで決める。
# 上から順に、最初に当てはまる状態にする。
#   blocked:   DIR/<N>.blocked.md がある
#   closed:    Issue が CLOSED
#   escalated: タイトルに「#N の CI 失敗」を含む Open な escalated Issue がある
#   ci:        head が impl-N の Open PR に、終わっていないチェックがある
#   open:      上のどれでもない
#   unknown:   gh が失敗した（終わったとみなさない）
#
# 出力: 1 行 1 件の「<N>\t<状態>\t<進捗印>」。進捗印は ci / open で「<Issue の updatedAt>/<PR の head の SHA>」、ほかは -
# 使い方: line-status.sh REPO DIR [--wait 秒]
#   REPO: OWNER/NAME  DIR: lines ディレクトリの絶対パス
#   --wait: blocked / closed / escalated のラインが出るか、時間切れまで待ってから出す（対象は毎回読み直す）
# 環境変数 LINE_STATUS_INTERVAL: --wait で読み直す間隔（秒。既定 60）
set -euo pipefail

usage() { echo "usage: line-status.sh REPO DIR [--wait 秒]" >&2; exit 2; }
[ "$#" -eq 2 ] || { [ "$#" -eq 4 ] && [ "$3" = --wait ]; } || usage
REPO=$1 DIR=$2 WAIT=${4:-0} INTERVAL=${LINE_STATUS_INTERVAL:-60}
case $WAIT in '' | *[!0-9]*) usage ;; esac

# state_of N: 「<状態>\t<進捗印>」を出す
state_of() {
  local n=$1 issue escalated pr sha pending
  if [ -f "$DIR/$n.blocked.md" ]; then printf 'blocked\t-'; return; fi
  issue=$(gh issue view "$n" --repo "$REPO" --json state,updatedAt --jq '.state + " " + .updatedAt') ||
    { printf 'unknown\t-'; return; }
  if [ "${issue% *}" = CLOSED ]; then printf 'closed\t-'; return; fi
  escalated=$(gh issue list --repo "$REPO" --label escalated --state open --limit 200 --json title \
    --jq "any(.[]; .title | contains(\"#$n の CI 失敗\"))") || { printf 'unknown\t-'; return; }
  if [ "$escalated" = true ]; then printf 'escalated\t-'; return; fi
  pr=$(gh pr list --repo "$REPO" --head "impl-$n" --state open --json headRefOid,statusCheckRollup \
    --jq '.[0] // empty | .headRefOid + " " + ([.statusCheckRollup[]?
      | select((.status // "COMPLETED") != "COMPLETED" or .state == "PENDING" or .state == "EXPECTED")]
      | length | tostring)') || { printf 'unknown\t-'; return; }
  read -r sha pending <<<"${pr:-- 0}"
  if [ "$pending" -gt 0 ]; then printf 'ci'; else printf 'open'; fi
  printf '\t%s/%s' "${issue#* }" "$sha"
}

scan() {
  local f n
  for f in "$DIR"/*.thread; do
    n=$(basename "$f" .thread)
    [ -f "$f" ] && [ ! -f "$DIR/$n.done" ] || continue
    printf '%s\t%s\n' "$n" "$(state_of "$n")"
  done
}

END=$((SECONDS + WAIT))
while :; do
  OUT=$(scan)
  if grep -qE $'\t(blocked|closed|escalated)\t' <<<"$OUT"; then break; fi
  LEFT=$((END - SECONDS))
  [ "$LEFT" -gt 0 ] || break
  sleep "$((LEFT < INTERVAL ? LEFT : INTERVAL))"
done
[ -z "$OUT" ] || printf '%s\n' "$OUT"
