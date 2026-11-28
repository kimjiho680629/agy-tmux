#!/usr/bin/env bash
# ==============================================================================
# agy-switcher.sh : fzf 기반 전체 tmux 세션/창/패인 및 agy 실시간 상태 스위처
# ==============================================================================
set -euo pipefail

SOCKET="${AGY_TMUX_SOCKET:-}"
LIST_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --list-only) LIST_ONLY=1; shift ;;
    *) shift ;;
  esac
done

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

FORMAT=$'#{session_name}:#{window_index}.#{pane_index}\t#{pane_id}\t#{?#{@agy_badge},#{@agy_badge},—}\t#{pane_current_command}\t#{pane_current_path}'
ITEMS="$(tmux_cmd list-panes -a -F "$FORMAT" 2>/dev/null || true)"

if [[ -z "$ITEMS" ]]; then
  echo "표시할 tmux 패인이 없습니다."
  exit 0
fi

if [[ "$LIST_ONLY" -eq 1 ]]; then
  printf '%s\n' "$ITEMS"
  exit 0
fi

if ! command -v fzf >/dev/null 2>&1; then
  printf '%s\n' "$ITEMS"
  exit 0
fi

SELECTED="$(printf '%s\n' "$ITEMS" | fzf \
  --delimiter=$'\t' \
  --with-nth=1,3,4,5 \
  --header="세션:창.패인 | agy 상태 | 명령 | 경로 (Enter: 이동, Esc: 취소)" \
  --preview="tmux ${SOCKET:+-L $SOCKET} capture-pane -p -t {2} | tail -n 30" \
  --preview-window=down:45%:wrap \
  --reverse || true)"

if [[ -n "$SELECTED" ]]; then
  TARGET_PANE="$(echo "$SELECTED" | cut -f2)"
  TARGET_SESS="$(echo "$SELECTED" | cut -f1 | cut -d: -f1)"
  tmux_cmd switch-client -t "=${TARGET_SESS}" 2>/dev/null || true
  tmux_cmd select-window -t "$TARGET_PANE"
  tmux_cmd select-pane -t "$TARGET_PANE"
fi
