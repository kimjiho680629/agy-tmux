#!/usr/bin/env bash
# ==============================================================================
# agy-pane-ask.sh : tmux 패인의 최근 출력(에러/로그)을 캡처해 agy -p 로 즉시 분석
# ==============================================================================
set -euo pipefail

TARGET=""
LINES=120
ASK_MODE=0
CUSTOM_QUESTION=""
MODEL="${AGY_TMUX_ASK_MODEL:-gemini-3.8-flash-low}"
OUTPUT_FORMAT="text"
SOCKET="${AGY_TMUX_SOCKET:-}"
NO_PAGER=0

usage() {
  cat <<'EOF'
사용법:
  agy-pane-ask.sh [옵션]

옵션:
  --target <pane_id>      캡처할 tmux 패인 ID (기본: 현재 활성 패인)
  --lines <N>             캡처할 최근 줄 수 (기본: 120)
  --ask                   팝업 내에서 사용자 질문을 직접 입력받아 질의
  --question <문장>       비대화형으로 질문 문자열 직접 지정
  --model <모델슬러그>    분석에 사용할 모델 (기본: gemini-3.8-flash-low)
  --json                  agy -p --output-format json 원본 출력 (스크립트/검증용)
  --no-pager              분석 후 엔터 대기/페이저 없이 즉시 종료
  -L, --socket <소켓명>   특정 tmux 소켓 대상 지정
  -h, --help              도움말 표시
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --lines) LINES="$2"; shift 2 ;;
    --ask) ASK_MODE=1; shift ;;
    --question) CUSTOM_QUESTION="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --json) OUTPUT_FORMAT="json"; NO_PAGER=1; shift ;;
    --no-pager) NO_PAGER=1; shift ;;
    -L|--socket) SOCKET="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "알 수 없는 옵션: $1" >&2; exit 1 ;;
  esac
done

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

CAPTURE_ARGS=(-p -J -S "-${LINES}")
if [[ -n "$TARGET" ]]; then
  CAPTURE_ARGS+=(-t "$TARGET")
fi

# 패인 출력 캡처 (후행 빈 줄 제거)
RAW_OUTPUT="$(tmux_cmd capture-pane "${CAPTURE_ARGS[@]}" | awk '{lines[NR]=$0; if ($0 ~ /[^[:space:]]/) last=NR} END {for (i=1; i<=last; i++) print lines[i]}')"

if [[ -z "$RAW_OUTPUT" ]]; then
  echo "캡처된 패인 출력이 비어 있습니다." >&2
  exit 1
fi

if [[ "$ASK_MODE" -eq 1 && -z "$CUSTOM_QUESTION" ]]; then
  echo "=== 캡처된 최근 터미널 출력 (마지막 10줄 미리보기) ==="
  echo "$RAW_OUTPUT" | tail -n 10
  echo "======================================================="
  read -r -p "agy에게 물어볼 질문 (엔터=에러/상황 자동 분석): " CUSTOM_QUESTION || true
fi

if [[ -z "$CUSTOM_QUESTION" ]]; then
  QUESTION="아래 터미널 출력에서 가장 최근에 발생한 오류나 핵심 상태를 진단하고, 원인과 바로 실행할 수 있는 해결 명령어를 한국어로 간결하게 제시해줘."
else
  QUESTION="$CUSTOM_QUESTION"
fi

PROMPT="$(cat <<EOF
${QUESTION}

--- [tmux 패인 캡처 출력 시작] ---
${RAW_OUTPUT}
--- [tmux 패인 캡처 출력 끝] ---
EOF
)"

if [[ "$OUTPUT_FORMAT" == "json" ]]; then
  agy -p "$PROMPT" --model "$MODEL" --output-format json --disable-slash-commands
  exit $?
fi

echo "🤖 agy (${MODEL})로 패인 출력 분석 중..."
echo ""
RESULT="$(agy -p "$PROMPT" --model "$MODEL" --disable-slash-commands)"

if [[ "$NO_PAGER" -eq 1 ]]; then
  printf '%s\n' "$RESULT"
else
  {
    printf '%s\n' "$RESULT"
    echo ""
    echo "-------------------------------------------------------"
    echo "(q를 눌러 팝업 닫기)"
  } | less -R
fi
