#!/usr/bin/env bash
# ==============================================================================
# agy-save-pane.sh : 현재 tmux 패인 로그를 파일로 저장하고 '@파일경로'를 클립보드에 복사
# - Linux · macOS · Windows (WSL2 / MSYS2) 통합 클립보드 지원
# ==============================================================================
set -euo pipefail

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PANE_ID="${1:-}"
LINES="${3:-500}"
SOCKET="${AGY_TMUX_SOCKET:-}"

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

OUT_DIR="/tmp/agy-pane-logs"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d_%H%M%S)"
SAFE_PANE="$(echo "${PANE_ID:-curr}" | tr -cd '[:alnum:]_-')"
OUT_FILE="${OUT_DIR}/pane_${SAFE_PANE}_${STAMP}.log"

CAPTURE_ARGS=(-p -J -S "-${LINES}")
[[ -n "$PANE_ID" ]] && CAPTURE_ARGS+=(-t "$PANE_ID")

tmux_cmd capture-pane "${CAPTURE_ARGS[@]}" > "$OUT_FILE"

AT_REF="@${OUT_FILE}"
printf '%s' "$AT_REF" | "${_SELF_DIR}/agy-clip-copy.sh" 2>/dev/null || true

if [[ -n "${TMUX:-}" || -n "$SOCKET" ]]; then
  tmux_cmd display-message "패인 로그 저장 및 클립보드 복사 완료: ${AT_REF}" >/dev/null 2>&1 || true
fi

printf '%s\n' "$OUT_FILE"
