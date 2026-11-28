#!/usr/bin/env bash
# ==============================================================================
# agy-log-toggle.sh : 현재 tmux 패인 출력 실시간 파일 녹화(pipe-pane) ON/OFF 토글
# - Linux · macOS · Windows (WSL2 / MSYS2) 호환 (BSD sed 미의존)
# ==============================================================================
set -euo pipefail

TARGET_PANE=""
SOCKET="${AGY_TMUX_SOCKET:-}"
LOG_DIR="${AGY_TMUX_LOG_DIR:-${HOME}/agy-logs}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET_PANE="$2"; shift 2 ;;
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --dir) LOG_DIR="$2"; shift 2 ;;
    *)
      if [[ -z "$TARGET_PANE" && "$1" == %* ]]; then
        TARGET_PANE="$1"
      fi
      shift
      ;;
  esac
done

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

if [[ -z "$TARGET_PANE" ]]; then
  TARGET_PANE="$(tmux_cmd display-message -p '#{pane_id}')"
fi

CURR_LOG="$(tmux_cmd display-message -p -t "$TARGET_PANE" '#{@agy_rec_file}' 2>/dev/null || true)"

if [[ -n "$CURR_LOG" ]]; then
  tmux_cmd pipe-pane -t "$TARGET_PANE"
  tmux_cmd set-option -p -u -t "$TARGET_PANE" @agy_rec_file >/dev/null 2>&1 || true
  tmux_cmd set-option -p -u -t "$TARGET_PANE" @agy_rec >/dev/null 2>&1 || true
  tmux_cmd display-message "⏹️ 화면 녹화 종료: ${CURR_LOG}" >/dev/null 2>&1 || true
  tmux_cmd refresh-client -S >/dev/null 2>&1 || true
  echo "STOPPED:${CURR_LOG}"
else
  mkdir -p "$LOG_DIR"
  SESS="$(tmux_cmd display-message -p -t "$TARGET_PANE" '#{session_name}' | tr -cd '[:alnum:]_-')"
  PNUM="$(tmux_cmd display-message -p -t "$TARGET_PANE" '#{pane_index}')"
  STAMP="$(date +%Y%m%d_%H%M%S)"
  LOG_FILE="${LOG_DIR}/${SESS}_p${PNUM}_${STAMP}.log"

  # 크로스 플랫폼 ANSI 이스케이프 제거 실시간 필터 (python3 -> perl -> cat 폴백)
  if command -v python3 >/dev/null 2>&1; then
    PIPE_CMD="python3 -u -c \"import re,sys; p=re.compile(r'\\x1b\\[[0-9;?]*[a-zA-Z]'); [sys.stdout.write(p.sub('', l)) or sys.stdout.flush() for l in sys.stdin]\" >> '${LOG_FILE}'"
  elif command -v perl >/dev/null 2>&1; then
    PIPE_CMD="perl -pe '\$|=1; s/\\e\\[[0-9;?]*[a-zA-Z]//g' >> '${LOG_FILE}'"
  else
    PIPE_CMD="cat >> '${LOG_FILE}'"
  fi

  tmux_cmd pipe-pane -o -t "$TARGET_PANE" "$PIPE_CMD"
  tmux_cmd set-option -p -t "$TARGET_PANE" @agy_rec_file "$LOG_FILE" >/dev/null 2>&1 || true
  tmux_cmd set-option -p -t "$TARGET_PANE" @agy_rec "🔴REC" >/dev/null 2>&1 || true
  tmux_cmd display-message "🔴 화면 실시간 녹화 시작: ${LOG_FILE}" >/dev/null 2>&1 || true
  tmux_cmd refresh-client -S >/dev/null 2>&1 || true
  echo "STARTED:${LOG_FILE}"
fi
