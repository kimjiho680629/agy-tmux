#!/usr/bin/env bash
# ==============================================================================
# agy-send-to-agy.sh : 현재 터미널 패인의 최근 출력을 저장해 같은 창의 제미나이(agy) 칸으로 직송
# (안전하게 '@로그경로 '만 입력창에 넣어주고 포커스 이동 — 자동 전송하지 않아 오발송 0%)
# ==============================================================================
set -euo pipefail

SOURCE_PANE=""
LINES=200
SOCKET="${AGY_TMUX_SOCKET:-}"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) SOURCE_PANE="$2"; shift 2 ;;
    --lines) LINES="$2"; shift 2 ;;
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *)
      if [[ -z "$SOURCE_PANE" && "$1" == %* ]]; then
        SOURCE_PANE="$1"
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

if [[ -z "$SOURCE_PANE" ]]; then
  SOURCE_PANE="$(tmux_cmd display-message -p '#{pane_id}')"
fi

WIN_ID="$(tmux_cmd display-message -p -t "$SOURCE_PANE" '#{window_id}')"

# 같은 창에서 현재 패인이 아닌 제미나이(agy) 패인 자동 탐색
CANDIDATES="$(tmux_cmd list-panes -t "$WIN_ID" -F $'#{pane_id}\x1f#{pane_current_command}\x1f#{@agy_badge}')"
AGY_PANE=""

# 1순위: 현재 실행 명령이 agy 인 다른 패인
AGY_PANE="$(awk -F$'\x1f' -v src="$SOURCE_PANE" '$1!=src && $2=="agy" {print $1; exit}' <<<"$CANDIDATES")"
# 2순위: @agy_badge에 제미나이/MAIN/SUB가 붙은 다른 패인
if [[ -z "$AGY_PANE" ]]; then
  AGY_PANE="$(awk -F$'\x1f' -v src="$SOURCE_PANE" '$1!=src && $3 ~ /제미나이|MAIN|SUB|대기|작업중/ {print $1; exit}' <<<"$CANDIDATES")"
fi

if [[ -z "$AGY_PANE" ]]; then
  tmux_cmd display-message "같은 창에서 보낼 제미나이(agy) 칸을 찾지 못했습니다. (Ctrl+b A로 먼저 여세요)" >/dev/null 2>&1 || true
  exit 1
fi

OUT_DIR="/tmp/agy-pane-logs"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d_%H%M%S)"
SAFE_SRC="$(echo "$SOURCE_PANE" | tr -cd '[:alnum:]_-')"
OUT_FILE="${OUT_DIR}/from_${SAFE_SRC}_${STAMP}.log"

tmux_cmd capture-pane -p -J -S "-${LINES}" -t "$SOURCE_PANE" \
  | awk '{lines[NR]=$0; if ($0 ~ /[^[:space:]]/) last=NR} END {for (i=1; i<=last; i++) print lines[i]}' \
  > "$OUT_FILE"

AT_TEXT="@${OUT_FILE} "

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "TARGET=${AGY_PANE} FILE=${OUT_FILE}"
  exit 0
fi

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 클립보드에도 함께 백업 복사 (Linux/macOS/Windows 통합)
printf '%s' "@${OUT_FILE}" | "${_SELF_DIR}/agy-clip-copy.sh" 2>/dev/null || true

# 제미나이 칸에 리터럴(-l)로 '@로그파일 ' 주입 후 포커스 이동 (Enter는 사용자가 직접 입력)
tmux_cmd send-keys -t "$AGY_PANE" -l "$AT_TEXT"
tmux_cmd select-pane -t "$AGY_PANE"
tmux_cmd display-message "터미널 출력(${LINES}줄)을 제미나이 입력창에 첨부했습니다! 질문을 이어서 입력하세요." >/dev/null 2>&1 || true
printf '%s\n' "$OUT_FILE"
