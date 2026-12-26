# shellcheck shell=bash
#
# /announce の本文を組み立てる。bin/worker.sh と tests/announce.sh が読む。
#
# macOS の bash は 3.2 なので、`${var,,}`・`mapfile`・連想配列など bash 4 の構文は
# 使わない（`${var,,}` で cue が空になり broker が 422 を返したことがある）。

# source_label <dir>
#   送り元の表示名を返す。broker はこれを通知のタイトルや吹き出しに使う。
#   - リポジトリ本体     : Claude · <リポジトリ名>
#   - worktree           : Claude · <リポジトリ名>/<worktree 名>
#   - git の管理外       : Claude · <dir の basename>
#   リポジトリ名は worktree からでも本体（共通 git dir）の側から取る。Orca などで
#   worktree を並べると、worktree 名だけではどのリポジトリの作業か分からないため。
#   hailer は source.label を 64 文字までしか受け付けず、超えると 422 で知らせごと拒む
#   ので、長い名前は先頭 63 文字 + … に切り詰める。bash の ${#var} や cut は数え方が
#   ロケールと実装で変わるため、常に文字で数える jq を使う。
source_label() {
  local dir="$1" toplevel="" git_dir="" common_dir="" name
  {
    read -r toplevel && read -r git_dir && read -r common_dir
  } <<EOF
$(git -C "$dir" rev-parse --path-format=absolute \
    --show-toplevel --git-dir --git-common-dir 2>/dev/null)
EOF
  if [ -z "$common_dir" ]; then
    name="$(basename "$dir")"
  else
    if [ "$(basename "$common_dir")" = ".git" ]; then
      name="$(basename "$(dirname "$common_dir")")"
    else
      name="$(basename "$common_dir" .git)"
    fi
    if [ "$git_dir" != "$common_dir" ]; then
      name="$name/$(basename "$toplevel")"
    fi
  fi

  jq -rn --arg label "Claude · $name" \
    '$label | if length > 64 then .[:63] + "…" else . end'
}

# announce_body <text> <task> <label>
#   /announce に送る JSON を 1 行で返す。TTS_NOTIFY_PRESET が空なら preset を
#   送らない（broker の HAILER_DEFAULT_PRESET に委ねる）。
announce_body() {
  local cue
  case "$(printf '%s' "${TTS_NOTIFY_CUE:-}" | tr '[:upper:]' '[:lower:]')" in
    true|1|yes|on) cue=true ;;
    *) cue=false ;;
  esac
  jq -cn --arg text "$1" --arg task "$2" --arg label "$3" \
    --arg preset "${TTS_NOTIFY_PRESET:-}" --argjson cue "$cue" \
    '{text: $text, task: $task, cue: $cue,
      source: {app: "claude-code", label: $label}}
     + (if $preset == "" then {} else {preset: $preset} end)'
}
