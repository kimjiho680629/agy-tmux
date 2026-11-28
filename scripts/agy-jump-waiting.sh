#!/usr/bin/env bash
# ==============================================================================
# agy-jump-waiting.sh : 승인 대기(🔔) 또는 오류(❌) 상태인 제미나이 패인으로 즉시 점프
# ==============================================================================
set -euo pipefail

SOCKET="${AGY_TMUX_SOCKET:-}"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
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

FORMAT=$'#{session_name}\x1f#{window_id}\x1f#{pane_id}\x1f#{@agy_confirm}\x1f#{@agy_state}\x1f#{@agy_badge}'
ALL_PANES="$(tmux_cmd list-panes -a -F "$FORMAT" 2>/dev/null || true)"

TARGET_LINE=""
# 1순위: 승인 대기(@agy_confirm == true) 또는 reviewing/authenticating
TARGET_LINE="$(awk -F$'\x1f' '$4=="true" || $5=="reviewing" || $5=="authenticating" {print; exit}' <<<"$ALL_PANES")"

# 2순위: 오류(@agy_state == error)
if [[ -z "$TARGET_LINE" ]]; then
  TARGET_LINE="$(awk -F$'\x1f' '$5=="error" {print; exit}' <<<"$ALL_PANES")"
fi

if [[ -z "$TARGET_LINE" ]]; then
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "NONE"
  else
    tmux_cmd display-message "현재 승인 대기나 오류가 발생한 제미나이가 없습니다 ✅" >/dev/null 2>&1 || true
  fi
  exit 0
fi

IFS=$'\x1f' read -r SESS WIN_ID PANE_ID CONF STATE BADGE <<<"$TARGET_LINE"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "JUMP:${SESS}:${PANE_ID}:${STATE}:${CONF}"
  exit 0
fi

tmux_cmd switch-client -t "=${SESS}" 2>/dev/null || true
tmux_cmd select-window -t "$WIN_ID"
tmux_cmd select-pane -t "$PANE_ID"
tmux_cmd display-message "이동 완료 -> ${SESS} (${BADGE:-$STATE})" >/dev/null 2>&1 || true
