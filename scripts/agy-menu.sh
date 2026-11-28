#!/usr/bin/env bash
# ==============================================================================
# agy-menu.sh : 단축키를 외우지 않아도 되는 한글 통합 팝업 메뉴 (F1 / Ctrl+b m / 클릭)
# ==============================================================================
set -euo pipefail

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_agy-platform.sh
source "${_SELF_DIR}/_agy-platform.sh"
SOURCE_PATH="$(agy_resolve_path "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SOURCE_PATH")/.." && pwd)"
SOCKET="${AGY_TMUX_SOCKET:-}"
TARGET_PANE="${1:-}"
LIST_ONLY=0
RUN_ACTION=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --target) TARGET_PANE="$2"; shift 2 ;;
    --list-only) LIST_ONLY=1; shift ;;
    --run) RUN_ACTION="$2"; shift 2 ;;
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
  TARGET_PANE="$(tmux_cmd display-message -p '#{pane_id}' 2>/dev/null || true)"
fi
PANE_PATH="$(tmux_cmd display-message -p -t "${TARGET_PANE:-}" '#{pane_current_path}' 2>/dev/null || pwd)"

MENU_ITEMS="$(cat <<'EOF'
1. 🔍 [에러 해결] 방금 터미널에 뜬 에러를 제미나이에게 바로 물어보기 (F2)	err
2. 📤 [제미나이 직송] 이 터미널 출력을 왼쪽 제미나이 입력창에 바로 첨부 (Ctrl+b P)	send-agy
3. 💬 [화면 질문] 지금 터미널 화면을 보여주며 제미나이에게 질문하기	ask
4. 🔔 [승인대기 점프] 승인 대기·오류 중인 제미나이로 즉시 이동 (Ctrl+b !)	jump-wait
5. 🤖 [제미나이 추가] 오른쪽에 제미나이(agy) 창 하나 더 열기	split-agy
6. ⚡ [자동승인 제미나이] 권한 안 묻는 제미나이(--dangerously-skip-permissions) 열기	split-yolo
7. 🛡️ [안전자동 제미나이] 샌드박스+자동모드(--mode auto --sandbox) 창 열기	split-safe
8. ⚙️ [옵션 지정 제미나이] 원하는 agy 옵션(퍼미션·모델 등) 직접 입력해 열기	split-custom
9. 💻 [터미널 추가] 아래쪽에 일반 터미널 창 하나 더 열기	split-shell
10. 🔀 [창 목록 이동] 켜둔 모든 제미나이/터미널 방 목록 보고 이동하기	switch
11. 📊 [사용량 상세] 제미나이 5시간/주간 잔여량·리셋시각 확인 및 새로고침 (Ctrl+b U)	usage
12. 💾 [작업실 저장] 재부팅 대비 현재 모든 작업실 저장 (복원: at restore)	save-state
13. 🔴 [화면 녹화 토글] 현재 칸 출력 파일 실시간 녹화 켜기/끄기 (Ctrl+b T)	rec-toggle
14. 📋 [화면 복사] 지금 화면 내용을 파일로 저장하고 클립보드(@경로) 복사	save
15. 🚪 [잠깐 나가기] 작업은 계속 돌리고 창만 닫기 (다시 'at' 치면 복귀)	detach
16. 📖 [도움말] 전체 단축키·퍼미션 옵션·사용법 보기 (스크롤/검색 가능)	help
EOF
)"

if [[ "$LIST_ONLY" -eq 1 ]]; then
  printf '%s\n' "$MENU_ITEMS"
  exit 0
fi

ACTION="$RUN_ACTION"
if [[ -z "$ACTION" ]]; then
  SELECTED="$(printf '%s\n' "$MENU_ITEMS" | fzf \
    --delimiter=$'\t' \
    --with-nth=1 \
    --reverse \
    --border \
    --header="제미나이(agy) + tmux 간편 메뉴  |  ↑↓ 이동 · Enter 선택 · Esc 닫기" || true)"
  [[ -z "$SELECTED" ]] && exit 0
  ACTION="$(echo "$SELECTED" | cut -f2)"
fi

case "$ACTION" in
  err)
    exec "${REPO_DIR}/scripts/agy-pane-ask.sh" ${SOCKET:+-L "$SOCKET"} --target "$TARGET_PANE" --lines 120
    ;;
  send-agy)
    "${REPO_DIR}/scripts/agy-send-to-agy.sh" ${SOCKET:+-L "$SOCKET"} --target "$TARGET_PANE" >/dev/null
    ;;
  ask)
    exec "${REPO_DIR}/scripts/agy-pane-ask.sh" ${SOCKET:+-L "$SOCKET"} --target "$TARGET_PANE" --lines 120 --ask
    ;;
  jump-wait)
    "${REPO_DIR}/scripts/agy-jump-waiting.sh" ${SOCKET:+-L "$SOCKET"}
    ;;
  usage)
    "${REPO_DIR}/scripts/agy-usage-status.sh" --detail ${SOCKET:+-L "$SOCKET"}
    if [[ -z "$RUN_ACTION" ]]; then
      echo ""
      read -r -p "엔터를 누르면 창이 닫힙니다..." _ || true
    fi
    ;;
  save-state)
    "${REPO_DIR}/scripts/agy-session-state.sh" save ${SOCKET:+-L "$SOCKET"}
    if [[ -z "$RUN_ACTION" ]]; then
      echo ""
      read -r -p "엔터를 누르면 창이 닫힙니다..." _ || true
    fi
    ;;
  rec-toggle)
    "${REPO_DIR}/scripts/agy-log-toggle.sh" ${SOCKET:+-L "$SOCKET"} --target "$TARGET_PANE" >/dev/null
    ;;
  split-agy)
    NEW_P="$(tmux_cmd split-window -h -p 45 -t "$TARGET_PANE" -c "$PANE_PATH" -P -F "#{pane_id}")"
    tmux_cmd set-option -p -t "$NEW_P" @agy_badge "🤖 제미나이"
    tmux_cmd send-keys -t "$NEW_P" "agy" C-m
    ;;
  split-yolo)
    NEW_P="$(tmux_cmd split-window -h -p 45 -t "$TARGET_PANE" -c "$PANE_PATH" -P -F "#{pane_id}")"
    tmux_cmd set-option -p -t "$NEW_P" @agy_badge "⚡ 제미나이(자동승인)"
    tmux_cmd send-keys -t "$NEW_P" "agy --dangerously-skip-permissions" C-m
    ;;
  split-safe)
    NEW_P="$(tmux_cmd split-window -h -p 45 -t "$TARGET_PANE" -c "$PANE_PATH" -P -F "#{pane_id}")"
    tmux_cmd set-option -p -t "$NEW_P" @agy_badge "🛡️ 제미나이(안전)"
    tmux_cmd send-keys -t "$NEW_P" "agy --mode auto --sandbox" C-m
    ;;
  split-custom)
    echo "=== 원하는 agy 옵션을 입력하세요 (예: --mode plan --model gemini-4-neon-high) ==="
    echo "  자주 쓰는 옵션: --dangerously-skip-permissions | --mode auto | --mode accept-edits | --mode plan | --sandbox | -c"
    read -r -p "agy 추가 옵션: " CUSTOM_OPTS || true
    NEW_P="$(tmux_cmd split-window -h -p 45 -t "$TARGET_PANE" -c "$PANE_PATH" -P -F "#{pane_id}")"
    tmux_cmd set-option -p -t "$NEW_P" @agy_badge "⚙️ 제미나이(옵션)"
    tmux_cmd send-keys -t "$NEW_P" "agy ${CUSTOM_OPTS}" C-m
    ;;
  split-shell)
    NEW_P="$(tmux_cmd split-window -v -p 35 -t "$TARGET_PANE" -c "$PANE_PATH" -P -F "#{pane_id}")"
    tmux_cmd set-option -p -t "$NEW_P" @agy_badge "💻 내 터미널"
    ;;
  switch)
    exec "${REPO_DIR}/scripts/agy-switcher.sh" ${SOCKET:+-L "$SOCKET"}
    ;;
  save)
    SAVED="$(AGY_TMUX_SOCKET="$SOCKET" "${REPO_DIR}/scripts/agy-save-pane.sh" "$TARGET_PANE" "$PANE_PATH" 500)"
    echo "저장 완료: $SAVED"
    echo "클립보드에 '@${SAVED}'가 복사되었습니다. 제미나이 입력창에 Ctrl+V로 붙여넣으세요!"
    if [[ -z "$RUN_ACTION" ]]; then
      read -r -p "엔터를 누르면 창이 닫힙니다..." _ || true
    fi
    ;;
  detach)
    tmux_cmd detach-client 2>/dev/null || true
    ;;
  help)
    if [[ -z "$RUN_ACTION" ]] && command -v less >/dev/null 2>&1; then
      "${REPO_DIR}/bin/at" help | less -R -P "도움말 (↑↓/휠 스크롤, /검색, q 닫기) "
    else
      "${REPO_DIR}/bin/at" help
    fi
    ;;
  *)
    echo "알 수 없는 메뉴 항목: $ACTION" >&2
    exit 1
    ;;
esac
