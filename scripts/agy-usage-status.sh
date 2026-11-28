#!/usr/bin/env bash
# ==============================================================================
# agy-usage-status.sh : 제미나이(agy) 상세 사용량·게이지·카운트다운·토큰 통합 엔진
# - Linux · macOS (Bash 3.2+) · Windows (WSL2 / MSYS2) 100% 크로스 플랫폼 호환
# - 하이브리드 캐시: agy 실행 중엔 title 페이로드(.quota 소수점)로 0ms 즉시 갱신,
#   대기 시엔 agy -p /usage 비동기 캐시(120초 TTL + POSIX 원자 락) 자동 폴백
# ==============================================================================
set -euo pipefail

# 공용 플랫폼 헬퍼 로드
_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_agy-platform.sh
source "${_SELF_DIR}/_agy-platform.sh"

CACHE_DIR="${AGY_USAGE_CACHE_DIR:-/tmp/agy-tmux-usage-${UID:-$(id -u)}}"
STATE_JSON="${CACHE_DIR}/state.json"
LOCK_DIR="${CACHE_DIR}/refresh.lock.d"
TTL="${AGY_USAGE_TTL:-120}"
SOCKET="${AGY_TMUX_SOCKET:-}"
WIDTH=200
MODE="status"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --refresh) MODE="refresh"; shift ;;
    --refresh-bg) MODE="refresh-bg"; shift ;;
    --detail) MODE="detail"; shift ;;
    --ingest-payload) MODE="ingest-payload"; shift ;;
    --parse-tsv) MODE="parse-tsv"; shift ;;
    --width) WIDTH="${2:-200}"; shift 2 ;;
    -L|--socket) SOCKET="$2"; shift 2 ;;
    --ttl) TTL="$2"; shift 2 ;;
    --cache-dir)
      CACHE_DIR="$2"
      STATE_JSON="${CACHE_DIR}/state.json"
      LOCK_DIR="${CACHE_DIR}/refresh.lock.d"
      shift 2
      ;;
    *) shift ;;
  esac
done

[[ "$WIDTH" =~ ^[0-9]+$ ]] || WIDTH=200
mkdir -p "$CACHE_DIR"

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

color_for_pct() {
  awk -v p="${1:-100}" 'BEGIN {
    v = p + 0;
    if (v < 20) printf "#[fg=#f7768e,bold]";
    else if (v < 50) printf "#[fg=#e0af68,bold]";
    else printf "#[fg=#9ece6a,bold]";
  }'
}

make_bar() {
  local pct="${1:-0}" slots="${2:-10}" color="${3:-#[fg=#9ece6a]}"
  local filled empty i bar_f="" bar_e=""
  filled="$(awk -v p="$pct" -v s="$slots" 'BEGIN {
    f = int((p + 0) / 100.0 * s + 0.5);
    if (f < 0) f = 0;
    if (f > s) f = s;
    print f;
  }')"
  empty=$((slots - filled))
  for ((i = 0; i < filled; i++)); do bar_f+="█"; done
  for ((i = 0; i < empty; i++)); do bar_e+="░"; done
  printf '%s%s#[fg=#3b4261]%s#[default]' "$color" "$bar_f" "$bar_e"
}

make_plain_bar() {
  local pct="${1:-0}" slots="${2:-12}"
  local filled empty i out=""
  filled="$(awk -v p="$pct" -v s="$slots" 'BEGIN {
    f = int((p + 0) / 100.0 * s + 0.5);
    if (f < 0) f = 0;
    if (f > s) f = s;
    print f;
  }')"
  empty=$((slots - filled))
  for ((i = 0; i < filled; i++)); do out+="█"; done
  for ((i = 0; i < empty; i++)); do out+="░"; done
  printf '%s' "$out"
}

format_countdown_and_time() {
  local iso="$1" time_fmt="$2" show_clock="${3:-1}"
  if [[ -z "$iso" || "$iso" == "null" || "$iso" == 1970-* ]]; then
    return 0
  fi
  local target_ep now_ep diff cd_str clock_str
  target_ep="$(agy_iso_to_epoch "$iso")"
  [[ "$target_ep" -le 0 ]] && return 0
  now_ep="$(date +%s)"
  diff=$((target_ep - now_ep))

  if [[ "$diff" -le 0 ]]; then
    cd_str="리셋임박"
  elif [[ "$diff" -ge 86400 ]]; then
    local days=$((diff / 86400))
    local hrs=$(((diff % 86400) / 3600))
    cd_str="${days}d$(printf '%02d' "$hrs")h"
  elif [[ "$diff" -ge 3600 ]]; then
    local hrs=$((diff / 3600))
    local mins=$(((diff % 3600) / 60))
    cd_str="${hrs}h$(printf '%02d' "$mins")m"
  else
    local mins=$(((diff + 59) / 60))
    cd_str="${mins}m"
  fi

  if [[ "$show_clock" -eq 1 ]]; then
    clock_str="$(agy_format_epoch_local "$target_ep" "$time_fmt")"
    if [[ -n "$clock_str" ]]; then
      printf '(%s·%s)' "$cd_str" "$clock_str"
    else
      printf '(%s)' "$cd_str"
    fi
  else
    printf '(%s)' "$cd_str"
  fi
}

fmt_pct() {
  awk -v v="$1" 'BEGIN {
    n = v + 0;
    if (n == int(n)) printf "%d", n;
    else printf "%.1f", n;
  }'
}

short_plan() {
  local p="$1"
  case "$p" in
    *"Ultra"*) echo "Ultra" ;;
    *"Pro"*) echo "Pro" ;;
    *"Enterprise"*) echo "Ent" ;;
    *"Free"*) echo "Free" ;;
    *) echo "$p" ;;
  esac
}

write_state_atomic() {
  local json="$1"
  local tmp
  tmp="$(mktemp "${CACHE_DIR}/.state.XXXXXX")"
  printf '%s\n' "$json" > "$tmp"
  mv -f "$tmp" "$STATE_JSON"
}

tsv_to_state_json() {
  local tsv="$1" prev_plan="${2:-}" prev_credits="${3:-}"
  local now_ep
  now_ep="$(date +%s)"
  local g5_p="null" g5_r="" gw_p="null" gw_r="" c5_p="null" c5_r="" cw_p="null" cw_r=""

  while IFS=$'\t' read -r model label pct rst; do
    [[ -z "$model" ]] && continue
    local num="${pct%%%}"
    [[ "$num" =~ ^[0-9]+(\.[0-9]+)?$ ]] || continue
    if [[ "$model" == Gemini* ]]; then
      if [[ "$label" == *"Five Hour"* ]]; then g5_p="$num"; g5_r="$rst"
      elif [[ "$label" == *"Weekly"* ]]; then gw_p="$num"; gw_r="$rst"; fi
    elif [[ "$model" == Claude* ]]; then
      if [[ "$label" == *"Five Hour"* ]]; then c5_p="$num"; c5_r="$rst"
      elif [[ "$label" == *"Weekly"* ]]; then cw_p="$num"; cw_r="$rst"; fi
    fi
  done <<<"$tsv"

  jq -n \
    --argjson updated_at "$now_ep" \
    --arg source "usage" \
    --arg plan_tier "$prev_plan" \
    --argjson g_5h_pct "$g5_p" --arg g_5h_reset "$g5_r" \
    --argjson g_wk_pct "$gw_p" --arg g_wk_reset "$gw_r" \
    --argjson c_5h_pct "$c5_p" --arg c_5h_reset "$c5_r" \
    --argjson c_wk_pct "$cw_p" --arg c_wk_reset "$cw_r" \
    --arg credits "$prev_credits" \
    '{
      updated_at: $updated_at, source: $source, plan_tier: $plan_tier,
      g_5h_pct: $g_5h_pct, g_5h_reset: $g_5h_reset,
      g_wk_pct: $g_wk_pct, g_wk_reset: $g_wk_reset,
      c_5h_pct: $c_5h_pct, c_5h_reset: $c_5h_reset,
      c_wk_pct: $c_wk_pct, c_wk_reset: $c_wk_reset,
      credits: $credits
    }'
}

render_status_from_state() {
  local json="$1" width="$2"
  local F=() _line
  while IFS= read -r _line; do
    F+=("$_line")
  done < <(jq -r '[
    (.plan_tier // ""),
    (.g_5h_pct // "" | tostring),
    (.g_5h_reset // ""),
    (.g_wk_pct // "" | tostring),
    (.g_wk_reset // ""),
    (.c_5h_pct // "" | tostring),
    (.c_wk_pct // "" | tostring)
  ] | .[]' <<<"$json" 2>/dev/null)

  local plan="${F[0]:-}" g5="${F[1]:-}" g5r="${F[2]:-}" gw="${F[3]:-}" gwr="${F[4]:-}" c5="${F[5]:-}" cw="${F[6]:-}"

  if [[ -z "$g5" && -z "$gw" ]]; then
    printf '#[fg=#565f89] 📊 Gemini 사용량 정보 없음 #[default]'
    return 0
  fi

  local out="#[fg=#7aa2f7,bold] 📊"
  if [[ -n "$plan" ]]; then
    out+=" [$(short_plan "$plan")]"
  else
    out+=" Gemini"
  fi
  out+="#[default] "

  local c_g5 c_gw p5 pw r5 rw b5 bw
  if [[ "$width" -ge 170 ]]; then
    if [[ -n "$g5" ]]; then
      c_g5="$(color_for_pct "$g5")"
      p5="$(fmt_pct "$g5")"
      b5="$(make_bar "$g5" 10 "$c_g5")"
      r5="$(format_countdown_and_time "$g5r" '%H:%M' 1)"
      out+="#[fg=#9aa5ce]5h ${b5} ${c_g5}${p5}%#[fg=#565f89]${r5}"
    fi
    if [[ -n "$gw" ]]; then
      c_gw="$(color_for_pct "$gw")"
      pw="$(fmt_pct "$gw")"
      bw="$(make_bar "$gw" 10 "$c_gw")"
      rw="$(format_countdown_and_time "$gwr" '%m/%d' 1)"
      [[ -n "$g5" ]] && out+=" #[fg=#565f89]│ "
      out+="#[fg=#9aa5ce]주간 ${bw} ${c_gw}${pw}%#[fg=#565f89]${rw}"
    fi
    if [[ -n "$c5" || -n "$cw" ]]; then
      local c_min="${c5:-100}"
      if [[ -n "$cw" ]] && awk -v a="$cw" -v b="$c_min" 'BEGIN{exit !(a+0 < b+0)}'; then
        c_min="$cw"
      fi
      local c_3p p3
      c_3p="$(color_for_pct "$c_min")"
      p3="$(fmt_pct "$c_min")"
      out+=" #[fg=#565f89]│ #[fg=#9aa5ce]3P ${c_3p}${p3}%"
    fi
  elif [[ "$width" -ge 125 ]]; then
    if [[ -n "$g5" ]]; then
      c_g5="$(color_for_pct "$g5")"
      p5="$(fmt_pct "$g5")"
      b5="$(make_bar "$g5" 5 "$c_g5")"
      r5="$(format_countdown_and_time "$g5r" '%H:%M' 0)"
      out+="#[fg=#9aa5ce]5h ${b5} ${c_g5}${p5}%#[fg=#565f89]${r5}"
    fi
    if [[ -n "$gw" ]]; then
      c_gw="$(color_for_pct "$gw")"
      pw="$(fmt_pct "$gw")"
      bw="$(make_bar "$gw" 5 "$c_gw")"
      rw="$(format_countdown_and_time "$gwr" '%m/%d' 0)"
      [[ -n "$g5" ]] && out+=" #[fg=#565f89]│ "
      out+="#[fg=#9aa5ce]주 ${bw} ${c_gw}${pw}%#[fg=#565f89]${rw}"
    fi
    if [[ -n "$c5" ]]; then
      out+=" #[fg=#565f89]│ #[fg=#9aa5ce]3P $(color_for_pct "$c5")$(fmt_pct "$c5")%"
    fi
  else
    if [[ -n "$g5" ]]; then
      out+="#[fg=#9aa5ce]5h:$(color_for_pct "$g5")$(fmt_pct "$g5")%"
    fi
    if [[ -n "$gw" ]]; then
      out+=" #[fg=#9aa5ce]주:$(color_for_pct "$gw")$(fmt_pct "$gw")%"
    fi
  fi

  printf '%s#[default] ' "$out"
}

do_refresh_sync() {
  local include_credits="${1:-0}"
  if ! agy_acquire_lock "$LOCK_DIR" 120; then
    return 0
  fi
  trap 'agy_release_lock "$LOCK_DIR"' RETURN

  local raw prev_plan="" prev_credits=""
  if [[ -s "$STATE_JSON" ]]; then
    prev_plan="$(jq -r '.plan_tier // ""' "$STATE_JSON" 2>/dev/null || true)"
    prev_credits="$(jq -r '.credits // ""' "$STATE_JSON" 2>/dev/null || true)"
  fi

  raw="$(agy_run_timeout 15 agy -p /usage 2>/dev/null | cat || true)"
  if [[ -z "$raw" ]] || ! grep -Fq "Remaining" <<<"$raw"; then
    return 1
  fi

  if [[ "$include_credits" -eq 1 ]]; then
    local cred_raw
    cred_raw="$(agy_run_timeout 10 agy -p /credits 2>/dev/null | awk '/Remaining credits/{print $NF; exit}' || true)"
    [[ -n "$cred_raw" ]] && prev_credits="$cred_raw"
  fi

  local state
  state="$(tsv_to_state_json "$raw" "$prev_plan" "$prev_credits")"
  write_state_atomic "$state"
  tmux_cmd refresh-client -S >/dev/null 2>&1 || true
  return 0
}

trigger_refresh_bg() {
  nohup "$0" --refresh ${SOCKET:+-L "$SOCKET"} --cache-dir "$CACHE_DIR" >/dev/null 2>&1 &
}

is_cache_stale() {
  if [[ ! -s "$STATE_JSON" ]]; then
    return 0
  fi
  local now updated age
  now="$(date +%s)"
  updated="$(jq -r '.updated_at // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
  age=$((now - updated))
  [[ "$age" -ge "$TTL" ]]
}

case "$MODE" in
  ingest-payload)
    PAYLOAD="$(cat)"
    HAS_Q="$(jq -r 'if (.quota != null and (.quota."gemini-5h" != null or .quota."gemini-weekly" != null)) then "yes" else "no" end' <<<"$PAYLOAD" 2>/dev/null || echo "no")"
    [[ "$HAS_Q" == "yes" ]] || exit 0

    PREV_CRED=""
    [[ -s "$STATE_JSON" ]] && PREV_CRED="$(jq -r '.credits // ""' "$STATE_JSON" 2>/dev/null || true)"
    NOW_EP="$(date +%s)"

    NEW_STATE="$(jq --argjson now "$NOW_EP" --arg credits "$PREV_CRED" '{
      updated_at: $now,
      source: "live",
      plan_tier: (.plan_tier // ""),
      g_5h_pct: (if .quota."gemini-5h".remaining_fraction != null then ((.quota."gemini-5h".remaining_fraction * 1000 | round) / 10) else null end),
      g_5h_reset: (.quota."gemini-5h".reset_time // ""),
      g_wk_pct: (if .quota."gemini-weekly".remaining_fraction != null then ((.quota."gemini-weekly".remaining_fraction * 1000 | round) / 10) else null end),
      g_wk_reset: (.quota."gemini-weekly".reset_time // ""),
      c_5h_pct: (if .quota."3p-5h".remaining_fraction != null then ((.quota."3p-5h".remaining_fraction * 1000 | round) / 10) else null end),
      c_5h_reset: (.quota."3p-5h".reset_time // ""),
      c_wk_pct: (if .quota."3p-weekly".remaining_fraction != null then ((.quota."3p-weekly".remaining_fraction * 1000 | round) / 10) else null end),
      c_wk_reset: (.quota."3p-weekly".reset_time // ""),
      credits: $credits
    }' <<<"$PAYLOAD" 2>/dev/null || true)"

    if [[ -n "$NEW_STATE" ]]; then
      write_state_atomic "$NEW_STATE"
    fi
    ;;

  parse-tsv)
    INPUT="$(cat)"
    ST="$(tsv_to_state_json "$INPUT" "Google AI Pro" "0")"
    render_status_from_state "$ST" "$WIDTH"
    printf '\n'
    ;;

  refresh)
    do_refresh_sync 0 || true
    if [[ -s "$STATE_JSON" ]]; then
      render_status_from_state "$(cat "$STATE_JSON")" "$WIDTH"
      printf '\n'
    fi
    ;;

  refresh-bg)
    trigger_refresh_bg
    ;;

  detail)
    echo "📊 제미나이(agy) 최신 사용량 · 크레딧 상세 조회 중..."
    do_refresh_sync 1 || true
    echo ""
    echo "============================================================================"
    echo "  📊 Antigravity CLI (agy) 상세 사용량 · 할당량 대시보드"
    echo "============================================================================"
    if [[ -s "$STATE_JSON" ]]; then
      ST="$(cat "$STATE_JSON")"
      PLAN="$(jq -r '.plan_tier // ""' <<<"$ST")"
      [[ -z "$PLAN" ]] && PLAN="확인 중(대화 시작 시 자동 표시)"
      CRED="$(jq -r '.credits // "0"' <<<"$ST")"
      [[ -z "$CRED" ]] && CRED="0"
      SRC="$(jq -r '.source // "usage"' <<<"$ST")"
      UPD="$(jq -r '.updated_at // 0' <<<"$ST")"
      UPD_STR="$(agy_format_epoch_local "$UPD" '%Y-%m-%d %H:%M:%S %Z')"
      [[ -z "$UPD_STR" ]] && UPD_STR="-"

      echo "  요금제: ${PLAN}   |   AI 추가 크레딧: ${CRED}   |   소스: ${SRC}"
      echo "----------------------------------------------------------------------------"
      printf "  %-18s %-14s %-16s %-10s %s\n" "모델 / 한도" "잔여 게이지" "잔여 / 사용" "남은시간" "리셋 예정 (로컬)"
      echo "----------------------------------------------------------------------------"

      print_row() {
        local title="$1" pct="$2" iso="$3"
        [[ -z "$pct" || "$pct" == "null" ]] && return 0
        local p_rem p_used bar cd_only rst_local
        p_rem="$(fmt_pct "$pct")"
        p_used="$(awk -v p="$pct" 'BEGIN { u=100-(p+0); if(u<0)u=0; if(u==int(u))printf "%d",u; else printf "%.1f",u }')"
        bar="$(make_plain_bar "$pct" 12)"
        cd_only="$(format_countdown_and_time "$iso" '%H:%M' 0 | tr -d '()')"
        [[ -z "$cd_only" ]] && cd_only="-"
        rst_local="-"
        if [[ -n "$iso" && "$iso" != 1970-* ]]; then
          rst_local="$(agy_format_iso_local "$iso" '%Y-%m-%d %H:%M %Z')"
          [[ -z "$rst_local" ]] && rst_local="$iso"
        fi
        printf "  %-18s [%s] %5s%% / %5s%%  %-10s %s\n" "$title" "$bar" "$p_rem" "$p_used" "$cd_only" "$rst_local"
      }

      print_row "Gemini 5시간"     "$(jq -r '.g_5h_pct' <<<"$ST")" "$(jq -r '.g_5h_reset' <<<"$ST")"
      print_row "Gemini 주간"      "$(jq -r '.g_wk_pct' <<<"$ST")" "$(jq -r '.g_wk_reset' <<<"$ST")"
      print_row "Claude/GPT 5시간" "$(jq -r '.c_5h_pct' <<<"$ST")" "$(jq -r '.c_5h_reset' <<<"$ST")"
      print_row "Claude/GPT 주간"  "$(jq -r '.c_wk_pct' <<<"$ST")" "$(jq -r '.c_wk_reset' <<<"$ST")"

      SESS_DETAIL="$(tmux_cmd display-message -p '#{@agy_sess_detail}' 2>/dev/null || true)"
      if [[ -n "$SESS_DETAIL" ]] && jq empty <<<"$SESS_DETAIL" >/dev/null 2>&1; then
        echo "----------------------------------------------------------------------------"
        echo "  💬 현재 작업실 활성 대화 상세"
        jq -r '
          "  • 활성 모델   : " + (.model // "-") + "\n" +
          "  • 컨텍스트    : " + (.ctx_str // "-") + (if .exceeds_200k then " (200K 초과)" else "" end) + "\n" +
          "  • 누적 토큰   : 입력 " + (.in_tok // "0") + " / 출력 " + (.out_tok // "0") + " / 캐시읽기 " + (.cache_tok // "0") +
          (if (.cost_usd != null and .cost_usd != "") then "\n  • 추정 비용   : $" + (.cost_usd | tostring) else "" end)
        ' <<<"$SESS_DETAIL"
      fi

      echo "----------------------------------------------------------------------------"
      echo "  마지막 갱신: ${UPD_STR} (대화 중 0ms 실시간 · 대기 시 ${TTL}초 자동 갱신)"
    else
      echo "  사용량 정보를 가져오지 못했습니다. 'agy -p /usage'로 직접 확인해 주세요."
    fi
    echo "============================================================================"
    ;;

  status|*)
    if is_cache_stale; then
      trigger_refresh_bg
    fi
    if [[ -s "$STATE_JSON" ]]; then
      render_status_from_state "$(cat "$STATE_JSON")" "$WIDTH"
    else
      printf '#[fg=#7aa2f7] 📊 Gemini 사용량 조회중... #[default]'
    fi
    ;;
esac
