#!/usr/bin/env bash
# ==============================================================================
# agy-title-tmux.sh : agy의 title 커스텀 스크립트 + tmux 실시간 상태·토큰·쿼터 연동
# - Linux · macOS (Bash 3.2+) · Windows (WSL2 / MSYS2) 호환
# ==============================================================================
set -euo pipefail

_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_agy-platform.sh
source "${_SELF_DIR}/_agy-platform.sh"
SOURCE_PATH="$(agy_resolve_path "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "$SOURCE_PATH")/.." && pwd)"

PAYLOAD="$(cat)"
if [[ -z "$PAYLOAD" ]]; then
  echo "agy"
  exit 0
fi

fmt_tokens() {
  awk -v n="${1:-0}" 'BEGIN {
    v = n + 0;
    if (v >= 1000000) printf "%.1fM", v / 1000000.0;
    else if (v >= 1000) printf "%.1fK", v / 1000.0;
    else printf "%d", v;
  }'
}

# Bash 3.2 호환 배열 파싱 (빈 필드 보존)
FIELDS=()
_line=""
while IFS= read -r _line; do
  FIELDS+=("$_line")
done < <(jq -r '
  [
    (.agent_state // "idle" | tostring),
    (.tool_confirmation_pending // false | tostring),
    ((.workspace.project_dir // .workspace.current_dir // .cwd // "") | split("/") | last // "workspace"),
    (.context_window.used_percentage // "" | if . == "" then "" else ((tonumber * 10 | round) / 10 | tostring) end),
    (.model.display_name // ""),
    (.subagents // [] | map(select(.status == "running")) | length | tostring),
    (.context_window.total_input_tokens // 0 | tostring),
    (.context_window.total_output_tokens // 0 | tostring),
    (.context_window.context_window_size // 0 | tostring),
    (.context_window.current_usage.cache_read_input_tokens // 0 | tostring),
    (.exceeds_200k_tokens // false | tostring),
    (.cost.total_usd // "" | tostring)
  ] | map(gsub("[\r\n]+"; " ")) | .[]
' <<<"$PAYLOAD" 2>/dev/null || printf 'idle\nfalse\nagy\n\n\n0\n0\n0\n0\n0\nfalse\n\n')

STATE="${FIELDS[0]:-idle}"
CONFIRM_PENDING="${FIELDS[1]:-false}"
PROJECT="${FIELDS[2]:-workspace}"
CTX_PCT="${FIELDS[3]:-}"
MODEL_NAME="${FIELDS[4]:-}"
RUNNING_SUBS="${FIELDS[5]:-0}"
IN_TOK="${FIELDS[6]:-0}"
OUT_TOK="${FIELDS[7]:-0}"
CTX_SIZE="${FIELDS[8]:-0}"
CACHE_TOK="${FIELDS[9]:-0}"
EXCEEDS_200K="${FIELDS[10]:-false}"
COST_USD="${FIELDS[11]:-}"

ICON="✅"
LABEL="대기"

if [[ "$CONFIRM_PENDING" == "true" ]]; then
  ICON="🔔"
  LABEL="승인대기"
else
  case "$STATE" in
    working)        ICON="🔄"; LABEL="작업중" ;;
    tool_use)       ICON="⚙️"; LABEL="도구실행" ;;
    reviewing)      ICON="📝"; LABEL="검토대기" ;;
    authenticating) ICON="🔐"; LABEL="인증필요" ;;
    initializing)   ICON="⏳"; LABEL="초기화" ;;
    error)          ICON="❌"; LABEL="오류" ;;
    *)              ICON="✅"; LABEL="대기" ;;
  esac
fi

CTX_STR=""
CTX_WARN=""
if [[ -n "$CTX_PCT" ]]; then
  CTX_STR=" ${CTX_PCT}%"
  if awk -v p="$CTX_PCT" 'BEGIN { exit !(p+0 >= 80.0) }' 2>/dev/null; then
    CTX_WARN=" ⚠️정리권장"
  fi
fi

SUB_STR=""
if [[ "${RUNNING_SUBS:-0}" -gt 0 ]]; then
  SUB_STR=" sub:${RUNNING_SUBS}"
fi

BADGE="${ICON} ${LABEL}${CTX_STR}${CTX_WARN}${SUB_STR}"
TITLE="${ICON} [${LABEL}] ${PROJECT}${CTX_STR}${CTX_WARN}"

TOT_TOK=$((IN_TOK + OUT_TOK))
SESS_CTX=""
if [[ "$TOT_TOK" -gt 0 && "$CTX_SIZE" -gt 0 ]]; then
  SESS_CTX="💬 $(fmt_tokens "$TOT_TOK")/$(fmt_tokens "$CTX_SIZE")(${CTX_PCT:-0}%)${CTX_WARN}"
elif [[ -n "$CTX_PCT" ]] && awk -v p="$CTX_PCT" 'BEGIN { exit !(p+0 > 0) }' 2>/dev/null; then
  SESS_CTX="💬 ${CTX_PCT}%${CTX_WARN}"
fi

USAGE_SCRIPT="${REPO_DIR}/scripts/agy-usage-status.sh"
if [[ -x "$USAGE_SCRIPT" ]]; then
  "$USAGE_SCRIPT" --ingest-payload ${AGY_TMUX_SOCKET:+-L "$AGY_TMUX_SOCKET"} ${AGY_USAGE_CACHE_DIR:+--cache-dir "$AGY_USAGE_CACHE_DIR"} <<<"$PAYLOAD" >/dev/null 2>&1 || true
fi

TMUX_SOCKET="${AGY_TMUX_SOCKET:-}"
TARGET_PANE="${TMUX_PANE:-}"

if [[ -n "$TARGET_PANE" && ( -n "${TMUX:-}" || -n "$TMUX_SOCKET" ) ]]; then
  TMUX_CMD=(tmux)
  [[ -n "$TMUX_SOCKET" ]] && TMUX_CMD=(tmux -L "$TMUX_SOCKET")

  "${TMUX_CMD[@]}" set-option -p -t "$TARGET_PANE" @agy_badge "$BADGE" >/dev/null 2>&1 || true
  "${TMUX_CMD[@]}" set-option -p -t "$TARGET_PANE" @agy_state "$STATE" >/dev/null 2>&1 || true
  "${TMUX_CMD[@]}" set-option -p -t "$TARGET_PANE" @agy_confirm "$CONFIRM_PENDING" >/dev/null 2>&1 || true

  if [[ -n "$MODEL_NAME" ]]; then
    "${TMUX_CMD[@]}" set-option -t "$TARGET_PANE" @agy_sess_model "🤖 ${MODEL_NAME}" >/dev/null 2>&1 || true
  fi
  if [[ -n "$SESS_CTX" ]]; then
    "${TMUX_CMD[@]}" set-option -t "$TARGET_PANE" @agy_sess_ctx "$SESS_CTX" >/dev/null 2>&1 || true
  fi

  DETAIL_JSON="$(jq -cn \
    --arg model "$MODEL_NAME" \
    --arg ctx_str "${SESS_CTX#💬 }" \
    --arg in_tok "$(fmt_tokens "$IN_TOK")" \
    --arg out_tok "$(fmt_tokens "$OUT_TOK")" \
    --arg cache_tok "$(fmt_tokens "$CACHE_TOK")" \
    --argjson exceeds_200k "$([[ "$EXCEEDS_200K" == "true" ]] && echo true || echo false)" \
    --arg cost_usd "$COST_USD" \
    '{model:$model, ctx_str:$ctx_str, in_tok:$in_tok, out_tok:$out_tok, cache_tok:$cache_tok, exceeds_200k:$exceeds_200k, cost_usd:$cost_usd}')"
  "${TMUX_CMD[@]}" set-option -t "$TARGET_PANE" @agy_sess_detail "$DETAIL_JSON" >/dev/null 2>&1 || true

  "${TMUX_CMD[@]}" refresh-client -S >/dev/null 2>&1 || true

  STATE_KEY="$(echo "${TMUX_SOCKET:-default}_${TARGET_PANE}" | tr -cd '[:alnum:]_-')"
  STATE_FILE="/tmp/agy-tmux-state-${STATE_KEY}.prev"
  PREV_KEY=""
  [[ -f "$STATE_FILE" ]] && PREV_KEY="$(cat "$STATE_FILE" 2>/dev/null || true)"
  CURR_KEY="${STATE}:${CONFIRM_PENDING}"
  printf '%s' "$CURR_KEY" > "$STATE_FILE" 2>/dev/null || true

  SHOULD_NOTIFY=0
  NOTIFY_TITLE=""
  NOTIFY_BODY=""

  if [[ "$CURR_KEY" != "$PREV_KEY" ]]; then
    if [[ "$CONFIRM_PENDING" == "true" ]]; then
      SHOULD_NOTIFY=1
      NOTIFY_TITLE="🔔 agy 승인 대기 (${PROJECT})"
      NOTIFY_BODY="tmux 패인 ${TARGET_PANE}에서 도구 승인 또는 응답을 기다리고 있습니다."
    elif [[ "$STATE" == "error" ]]; then
      SHOULD_NOTIFY=1
      NOTIFY_TITLE="❌ agy 오류 발생 (${PROJECT})"
      NOTIFY_BODY="tmux 패인 ${TARGET_PANE}에서 오류가 발생했습니다."
    elif [[ "$STATE" == "idle" && ( "$PREV_KEY" == working:* || "$PREV_KEY" == tool_use:* ) ]]; then
      SHOULD_NOTIFY=1
      NOTIFY_TITLE="✅ agy 작업 완료 (${PROJECT})"
      NOTIFY_BODY="tmux 패인 ${TARGET_PANE}의 에이전트 턴이 완료되었습니다."
    fi
  fi

  if [[ "$SHOULD_NOTIFY" -eq 1 && "${AGY_TMUX_NO_NOTIFY:-0}" != "1" ]]; then
    ACTIVE_FLAGS="$("${TMUX_CMD[@]}" display-message -p -t "$TARGET_PANE" '#{window_active}#{pane_active}' 2>/dev/null || echo "00")"
    if [[ "$ACTIVE_FLAGS" != "11" || "${AGY_TMUX_NOTIFY_ALWAYS:-0}" == "1" ]]; then
      "${REPO_DIR}/scripts/agy-notify.sh" "$NOTIFY_TITLE" "$NOTIFY_BODY" >/dev/null 2>&1 || true
      "${TMUX_CMD[@]}" display-message -t "$TARGET_PANE" "$NOTIFY_TITLE" >/dev/null 2>&1 || true
    fi
  fi
fi

printf '%s\n' "$TITLE"
