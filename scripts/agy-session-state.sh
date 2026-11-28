#!/usr/bin/env bash
# ==============================================================================
# agy-session-state.sh : PC 재부팅 대비 tmux + agy 작업실 스냅샷 저장 및 원클릭 복원
# - agy가 실행 중이던 칸은 복원 시 자동으로 'agy --continue'로 최근 대화 이어하기
# - 외부 tmux 플러그인 없이 순수 bash + jq 만으로 경량 동작
# ==============================================================================
set -euo pipefail

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_agy-platform.sh
source "${_SELF_DIR}/_agy-platform.sh"
SOURCE_PATH="$(agy_resolve_path "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SOURCE_PATH")/.." && pwd)"
TMUX_CONF="${AGY_TMUX_CONF:-${REPO_DIR}/tmux.conf}"

ACTION="${1:-help}"
shift || true

SOCKET="${AGY_TMUX_SOCKET:-}"
STATE_FILE="${AGY_TMUX_STATE_FILE:-${HOME}/.local/state/agy-tmux/snapshot.json}"
DRY_CMD=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --file) STATE_FILE="$2"; shift 2 ;;
    --test-agy-cmd) DRY_CMD="$2"; shift 2 ;;
    -h|--help) ACTION="help"; shift ;;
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

case "$ACTION" in
  save)
    mkdir -p "$(dirname "$STATE_FILE")"
    if ! tmux_cmd list-sessions >/dev/null 2>&1; then
      echo "저장할 실행 중인 작업실(tmux 세션)이 없습니다." >&2
      exit 1
    fi

    # 모든 패인 메타데이터를 Unit Separator(\x1f)로 안전하게 수집
    RAW_LINES="$(tmux_cmd list-panes -a -F $'#{session_name}\x1f#{window_index}\x1f#{window_name}\x1f#{pane_index}\x1f#{pane_current_path}\x1f#{pane_current_command}\x1f#{?#{@agy_badge},#{@agy_badge},}\x1f#{window_layout}')"

    jq -Rn --arg saved_at "$(date -Iseconds)" '
      [inputs | select(length > 0) | split("\u001f") | {
        session: .[0],
        window_index: (.[1] | tonumber),
        window_name: .[2],
        pane_index: (.[3] | tonumber),
        path: .[4],
        command: .[5],
        badge: .[6],
        layout: .[7],
        is_agy: (.[5] == "agy" or (.[6] | test("제미나이|MAIN|SUB|WT:|작업중|대기|승인대기|오류")))
      }]
      | group_by(.session)
      | map({
          name: .[0].session,
          windows: (
            group_by(.window_index)
            | map({
                index: .[0].window_index,
                name: .[0].window_name,
                layout: .[0].layout,
                panes: (sort_by(.pane_index) | map({path, command, badge, is_agy}))
              })
          )
        })
      | { saved_at: $saved_at, sessions: . }
    ' <<<"$RAW_LINES" > "$STATE_FILE"

    SESS_CNT="$(jq '.sessions | length' "$STATE_FILE")"
    PANE_CNT="$(jq '[.sessions[].windows[].panes[]] | length' "$STATE_FILE")"
    echo "저장 완료: 작업실 ${SESS_CNT}개 (칸 ${PANE_CNT}개) -> ${STATE_FILE}"
    ;;

  restore)
    if [[ ! -f "$STATE_FILE" ]]; then
      echo "저장된 스냅샷이 없습니다: ${STATE_FILE}" >&2
      echo "먼저 'at save' 로 현재 작업실 상태를 저장해 두세요." >&2
      exit 1
    fi

    CONF_ARGS=()
    [[ -f "$TMUX_CONF" ]] && CONF_ARGS=(-f "$TMUX_CONF")

    RESTORED=0
    SKIPPED=0

    while IFS= read -r sess_json; do
      SNAME="$(jq -r '.name' <<<"$sess_json")"
      if tmux_cmd has-session -t "=${SNAME}" 2>/dev/null; then
        echo "건너뜀 (이미 실행 중): ${SNAME}"
        SKIPPED=$((SKIPPED + 1))
        continue
      fi

      FIRST_WIN=1
      while IFS= read -r win_json; do
        WNAME="$(jq -r '.name' <<<"$win_json")"
        WLAYOUT="$(jq -r '.layout' <<<"$win_json")"
        P0_PATH="$(jq -r '.panes[0].path' <<<"$win_json")"
        [[ -d "$P0_PATH" ]] || P0_PATH="$HOME"

        if [[ "$FIRST_WIN" -eq 1 ]]; then
          tmux_cmd ${CONF_ARGS[@]+"${CONF_ARGS[@]}"} new-session -d -s "$SNAME" -n "$WNAME" -c "$P0_PATH" -x 180 -y 50
          FIRST_WIN=0
        else
          tmux_cmd new-window -d -t "=${SNAME}" -n "$WNAME" -c "$P0_PATH"
        fi

        WIN_TARGET="=${SNAME}:${WNAME}"
        PANE_IDS=()
        P0_ID="$(tmux_cmd list-panes -t "$WIN_TARGET" -F '#{pane_id}' | head -n 1)"
        PANE_IDS+=("$P0_ID")

        P_TOTAL="$(jq '.panes | length' <<<"$win_json")"
        for ((i = 1; i < P_TOTAL; i++)); do
          PI_PATH="$(jq -r ".panes[$i].path" <<<"$win_json")"
          [[ -d "$PI_PATH" ]] || PI_PATH="$HOME"
          NEW_PID="$(tmux_cmd split-window -h -t "${PANE_IDS[0]}" -c "$PI_PATH" -P -F '#{pane_id}')"
          PANE_IDS+=("$NEW_PID")
        done

        # 원래 분할 레이아웃 복원
        if [[ -n "$WLAYOUT" ]]; then
          tmux_cmd select-layout -t "$WIN_TARGET" "$WLAYOUT" >/dev/null 2>&1 || true
        fi

        # 각 패인의 배지 및 agy(--continue) 재기동
        for ((i = 0; i < P_TOTAL; i++)); do
          PID="${PANE_IDS[$i]}"
          PBADGE="$(jq -r ".panes[$i].badge" <<<"$win_json")"
          IS_AGY="$(jq -r ".panes[$i].is_agy" <<<"$win_json")"
          [[ -n "$PBADGE" ]] && tmux_cmd set-option -p -t "$PID" @agy_badge "$PBADGE" >/dev/null 2>&1 || true
          if [[ "$IS_AGY" == "true" ]]; then
            local_cmd="${DRY_CMD:-agy --continue}"
            tmux_cmd send-keys -t "$PID" "$local_cmd" C-m
          fi
        done

        tmux_cmd select-pane -t "${PANE_IDS[0]}" >/dev/null 2>&1 || true
      done < <(jq -c '.windows[]' <<<"$sess_json")

      echo "복원 완료: ${SNAME}"
      RESTORED=$((RESTORED + 1))
    done < <(jq -c '.sessions[]' "$STATE_FILE")

    echo "=== 작업실 복원 완료: 복원 ${RESTORED}개 / 이미 실행중 ${SKIPPED}개 ==="
    ;;

  show)
    if [[ ! -f "$STATE_FILE" ]]; then
      echo "저장된 스냅샷이 없습니다."
      exit 0
    fi
    jq -r '"저장 시각: " + .saved_at, (.sessions[] | "• " + .name + " (" + ([.windows[].panes[]] | length | tostring) + "칸)")' "$STATE_FILE"
    ;;

  *)
    echo "사용법: $0 <save|restore|show> [-L <소켓>] [--file <경로>]"
    ;;
esac
