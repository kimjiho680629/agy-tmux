#!/usr/bin/env bash
# ==============================================================================
# agy-hook-tmux.sh : agy hooks.json (Stop / PostToolUse) -> tmux 알림·상태 연동
# - Linux · macOS (Bash 3.2+) · Windows (WSL2 / MSYS2) 호환
# - 주의: agy 훅 계약에 따라 stdout에는 오직 규격 JSON만 출력해야 함!
# ==============================================================================
set -euo pipefail

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_agy-platform.sh
source "${_SELF_DIR}/_agy-platform.sh"
SOURCE_PATH="$(agy_resolve_path "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SOURCE_PATH")/.." && pwd)"

EVENT="stop"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --event) EVENT="$2"; shift 2 ;;
    *) shift ;;
  esac
done

PAYLOAD="$(cat)"

TMUX_SOCKET="${AGY_TMUX_SOCKET:-}"
TARGET_PANE="${TMUX_PANE:-}"

notify_tmux() {
  local badge="$1"
  local title="$2"
  local body="$3"

  if [[ -n "$TARGET_PANE" && ( -n "${TMUX:-}" || -n "$TMUX_SOCKET" ) ]]; then
    local cmd=(tmux)
    [[ -n "$TMUX_SOCKET" ]] && cmd=(tmux -L "$TMUX_SOCKET")

    "${cmd[@]}" set-option -p -t "$TARGET_PANE" @agy_badge "$badge" >/dev/null 2>&1 || true
    "${cmd[@]}" set-option -p -t "$TARGET_PANE" @agy_last_hook "$title" >/dev/null 2>&1 || true
    "${cmd[@]}" display-message -t "$TARGET_PANE" "$title" >/dev/null 2>&1 || true
    "${cmd[@]}" refresh-client -S >/dev/null 2>&1 || true
  fi

  if [[ "${AGY_TMUX_NO_NOTIFY:-0}" != "1" ]]; then
    "${REPO_DIR}/scripts/agy-notify.sh" "$title" "$body" >/dev/null 2>&1 || true
  fi
}

case "$EVENT" in
  stop)
    FIELDS=()
    _line=""
    while IFS= read -r _line; do
      FIELDS+=("$_line")
    done < <(jq -r '
      [
        (.fullyIdle // true | tostring),
        (.terminationReason // "model_stop" | tostring),
        (.error // "" | tostring),
        ((.workspacePaths[0] // "") | split("/") | last // "workspace")
      ] | map(gsub("[\r\n]+"; " ")) | .[]
    ' <<<"$PAYLOAD" 2>/dev/null || printf 'true\nmodel_stop\n\nworkspace\n')

    FULLY_IDLE="${FIELDS[0]:-true}"
    REASON="${FIELDS[1]:-model_stop}"
    ERR_MSG="${FIELDS[2]:-}"
    PROJECT="${FIELDS[3]:-workspace}"

    if [[ "$REASON" == "error" || "$REASON" == "ERROR" || -n "$ERR_MSG" ]]; then
      notify_tmux "❌ 오류" "❌ agy 종료(오류): ${PROJECT}" "${ERR_MSG:-실행 오류 발생}"
    elif [[ "$FULLY_IDLE" == "true" ]]; then
      notify_tmux "✅ 완료" "✅ agy 작업 완료: ${PROJECT}" "종료 사유: ${REASON}"
    else
      notify_tmux "⏳ 백그라운드" "⏳ agy 턴 종료(백그라운드 실행중): ${PROJECT}" "백그라운드 작업이 남아 있습니다."
    fi

    if [[ "${AGY_TMUX_NO_USAGE_REFRESH:-0}" != "1" && -x "${REPO_DIR}/scripts/agy-usage-status.sh" ]]; then
      "${REPO_DIR}/scripts/agy-usage-status.sh" --refresh-bg ${TMUX_SOCKET:+-L "$TMUX_SOCKET"} >/dev/null 2>&1 || true
    fi

    printf '{"decision":"allow"}\n'
    ;;

  post-tool)
    FIELDS=()
    _line=""
    while IFS= read -r _line; do
      FIELDS+=("$_line")
    done < <(jq -r '
      [
        (.toolCall.name // "tool" | tostring),
        (.error // "" | tostring),
        ((.workspacePaths[0] // "") | split("/") | last // "workspace")
      ] | map(gsub("[\r\n]+"; " ")) | .[]
    ' <<<"$PAYLOAD" 2>/dev/null || printf 'tool\n\nworkspace\n')

    TOOL_NAME="${FIELDS[0]:-tool}"
    ERR_MSG="${FIELDS[1]:-}"
    PROJECT="${FIELDS[2]:-workspace}"

    if [[ -n "$ERR_MSG" ]]; then
      notify_tmux "⚠️ 도구실패:${TOOL_NAME}" "⚠️ 도구 오류(${TOOL_NAME}): ${PROJECT}" "$ERR_MSG"
    fi

    printf '{}\n'
    ;;

  *)
    printf '{}\n'
    ;;
esac
