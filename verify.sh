#!/usr/bin/env bash
# ==============================================================================
# verify.sh : tmux 3.8 + Antigravity CLI (agy) 통합 실환경 E2E 검증 슈트
# 격리된 tmux 소켓(-L)을 사용하여 사용자 기존 tmux 환경에 영향 없이 전체 검증 수행
# ==============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOCK="agy-verify-$$"
TMP_ROOT="$(mktemp -d /tmp/agy-tmux-verify.XXXXXX)"
PASS_COUNT=0
FAIL_COUNT=0
RESULTS=()

cleanup() {
  tmux -L "$SOCK" kill-server >/dev/null 2>&1 || true
  rm -rf "$TMP_ROOT" /tmp/agy-tmux-state-"${SOCK}"* >/dev/null 2>&1 || true
}
trap cleanup EXIT

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  RESULTS+=("PASS | $1 | $2")
  printf '[PASS] %-38s : %s\n' "$1" "$2"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  RESULTS+=("FAIL | $1 | $2")
  printf '[FAIL] %-38s : %s\n' "$1" "$2" >&2
}

assert_eq() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    return 0
  else
    echo "  불일치(${name}): 예상='${expected}', 실제='${actual}'" >&2
    return 1
  fi
}

echo "========================================================================"
echo " tmux $(tmux -V | awk '{print $2}') + Antigravity CLI ($(agy --version)) 실환경 통합 검증 시작"
echo " 격리 소켓: ${SOCK} | 임시 디렉토리: ${TMP_ROOT}"
echo "========================================================================"

# ------------------------------------------------------------------------------
# T1. tmux.conf 로드 및 tmux 3.8 핵심 옵션·단축키 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T1] tmux.conf 문법 및 핵심 옵션 검증 ---"
T1_OK=1
CONF_ERR="$(tmux -L "$SOCK" -f "${REPO_DIR}/tmux.conf" new-session -d -s base -c "$REPO_DIR" -x 160 -y 45 2>&1)" || T1_OK=0
if [[ -n "$CONF_ERR" ]]; then
  echo "  tmux.conf 로드 경고/오류: $CONF_ERR" >&2
  T1_OK=0
fi

if [[ "$T1_OK" -eq 1 ]]; then
  OPT_EXT="$(tmux -L "$SOCK" show-options -sv extended-keys)"
  OPT_FMT="$(tmux -L "$SOCK" show-options -sv extended-keys-format)"
  OPT_PASS="$(tmux -L "$SOCK" show-options -gv allow-passthrough)"
  OPT_ESC="$(tmux -L "$SOCK" show-options -sv escape-time)"
  OPT_FOC="$(tmux -L "$SOCK" show-options -sv focus-events)"
  OPT_HIST="$(tmux -L "$SOCK" show-options -gv history-limit)"
  OPT_TITLE="$(tmux -L "$SOCK" show-options -gv set-titles)"
  OPT_PB="$(tmux -L "$SOCK" show-options -gv pane-border-status)"
  OPT_PREF="$(tmux -L "$SOCK" show-options -gv prefix)"

  assert_eq "extended-keys" "on" "$OPT_EXT" || T1_OK=0
  assert_eq "extended-keys-format" "csi-u" "$OPT_FMT" || T1_OK=0
  assert_eq "allow-passthrough" "on" "$OPT_PASS" || T1_OK=0
  assert_eq "escape-time" "10" "$OPT_ESC" || T1_OK=0
  assert_eq "focus-events" "on" "$OPT_FOC" || T1_OK=0
  assert_eq "history-limit" "50000" "$OPT_HIST" || T1_OK=0
  assert_eq "set-titles" "on" "$OPT_TITLE" || T1_OK=0
  assert_eq "pane-border-status" "top" "$OPT_PB" || T1_OK=0
  assert_eq "prefix" "C-b" "$OPT_PREF" || T1_OK=0

  # agy 전용 바인딩 확인
  KEYS_OUT="$(tmux -L "$SOCK" list-keys -T prefix)"
  for k in " E " " Q " " A " " S " " W " " g "; do
    if ! grep -Fq "$k" <<<"$KEYS_OUT"; then
      echo "  바인딩 누락: prefix +${k}" >&2
      T1_OK=0
    fi
  done
fi

if [[ "$T1_OK" -eq 1 ]]; then
  pass "T1. tmux.conf 로드 및 3.8 옵션/바인딩" "에러 0건, extended-keys(csi-u)·passthrough·50000줄·전용키 6종 확인"
else
  fail "T1. tmux.conf 로드 및 3.8 옵션/바인딩" "옵션 또는 바인딩 검증 실패"
fi

# ------------------------------------------------------------------------------
# T2. agy-tmux 멀티 패인 런처 (dev / pair / 멱등성) 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T2] agy-tmux 멀티 패인 런처 검증 ---"
T2_OK=1
OUT_DEV="$("${REPO_DIR}/bin/agy-tmux" -L "$SOCK" -d -l dev -n test-dev --cmd "sleep 30" "$REPO_DIR")"
OUT_DUP="$("${REPO_DIR}/bin/agy-tmux" -L "$SOCK" -d -l dev -n test-dev --cmd "sleep 30" "$REPO_DIR")"
OUT_PAIR="$("${REPO_DIR}/bin/agy-tmux" -L "$SOCK" -d -l pair -n test-pair --cmd "sleep 30" "$REPO_DIR")"

DEV_PANES="$(tmux -L "$SOCK" list-panes -t '=test-dev:main' | wc -l | tr -d ' ')"
PAIR_PANES="$(tmux -L "$SOCK" list-panes -t '=test-pair:main' | wc -l | tr -d ' ')"
DEV_BADGES="$(tmux -L "$SOCK" list-panes -t '=test-dev:main' -F '#{@agy_badge}' | tr '\n' ',')"

assert_eq "dev 생성" "CREATED:test-dev" "$OUT_DEV" || T2_OK=0
assert_eq "dev 중복방지" "EXISTING:test-dev" "$OUT_DUP" || T2_OK=0
assert_eq "pair 생성" "CREATED:test-pair" "$OUT_PAIR" || T2_OK=0
assert_eq "dev 패인수" "3" "$DEV_PANES" || T2_OK=0
assert_eq "pair 패인수" "4" "$PAIR_PANES" || T2_OK=0

if [[ "$T2_OK" -eq 1 ]]; then
  pass "T2. agy-tmux 런처 (dev/pair/재접속)" "dev=3패인, pair=4패인, 중복생성 방지, 배지=[${DEV_BADGES%,}]"
else
  fail "T2. agy-tmux 런처 (dev/pair/재접속)" "레이아웃 또는 멱등성 검증 실패"
fi

# ------------------------------------------------------------------------------
# T3. 실제 agy TUI의 tmux 패인 실행·인라인 렌더링·리사이즈 생존 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T3] 실제 agy TUI tmux 실행 및 리사이즈 생존 검증 ---"
T3_OK=1
TUI_PANE="$(tmux -L "$SOCK" new-window -d -t '=base' -n 'agy-tui' -c "$REPO_DIR" -P -F '#{pane_id}')"
# 기존 사용자 settings.json을 건드리지 않고 --settings 로 세션 전용 tmux 최적화 옵션 + title 스크립트 주입
TUI_SETTINGS="{\"altScreenMode\":\"never\",\"clearScrollbackOnResize\":false,\"title\":{\"type\":\"command\",\"command\":\"${REPO_DIR}/scripts/agy-title-tmux.sh\"}}"
tmux -L "$SOCK" send-keys -t "$TUI_PANE" "AGY_TMUX_SOCKET='${SOCK}' AGY_TMUX_NO_NOTIFY=1 agy --settings '${TUI_SETTINGS}'" C-m

TUI_READY=0
TUI_CAPTURE=""
for _ in $(seq 1 30); do
  sleep 0.5
  _cur_cmd="$(tmux -L "$SOCK" display-message -p -t "$TUI_PANE" '#{pane_current_command}' || true)"
  TUI_CAPTURE="$(tmux -L "$SOCK" capture-pane -p -t "$TUI_PANE" || true)"
  if [[ "$_cur_cmd" == "agy" ]] && grep -qE "Antigravity|Gemini|auto|Ctrl|Shift|/|›|>" <<<"$TUI_CAPTURE"; then
    TUI_READY=1
    break
  fi
done

PANE_CMD="$(tmux -L "$SOCK" display-message -p -t "$TUI_PANE" '#{pane_current_command}')"
# 리사이즈 테스트 (좌우 분할 후 닫기로 패인 크기 변동 유발)
TEMP_SPLIT="$(tmux -L "$SOCK" split-window -h -p 35 -t "$TUI_PANE" -c "$REPO_DIR" -P -F '#{pane_id}')"
sleep 1
tmux -L "$SOCK" kill-pane -t "$TEMP_SPLIT"
sleep 0.5
LIVE_BADGE="$(tmux -L "$SOCK" display-message -p -t "$TUI_PANE" '#{@agy_badge}')"
PANE_CMD_AFTER="$(tmux -L "$SOCK" display-message -p -t "$TUI_PANE" '#{pane_current_command}')"
TUI_CAPTURE_AFTER="$(tmux -L "$SOCK" capture-pane -p -t "$TUI_PANE" || true)"

# 안전 종료
tmux -L "$SOCK" send-keys -t "$TUI_PANE" C-c
sleep 0.3
tmux -L "$SOCK" send-keys -t "$TUI_PANE" C-c
sleep 0.3
tmux -L "$SOCK" kill-window -t '=base:agy-tui' 2>/dev/null || true

if [[ "$TUI_READY" -eq 1 && "$PANE_CMD_AFTER" == "agy" && -n "$TUI_CAPTURE_AFTER" ]]; then
  pass "T3. 실제 agy TUI 실행/리사이즈 생존" "프로세스='${PANE_CMD}'->'${PANE_CMD_AFTER}', 실연동 배지='${LIVE_BADGE:-미설정}'"
else
  echo "  TUI_READY=$TUI_READY PANE_CMD=$PANE_CMD PANE_CMD_AFTER=$PANE_CMD_AFTER LIVE_BADGE=$LIVE_BADGE" >&2
  echo "  캡처 일부: $(echo "$TUI_CAPTURE" | head -n 8)" >&2
  fail "T3. 실제 agy TUI 실행/리사이즈 생존" "agy TUI 기동 또는 리사이즈 후 유지 확인 실패"
fi

# ------------------------------------------------------------------------------
# T4. tmux capture-pane -> agy -p 패인 에러 자동 분석 E2E 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T4] capture-pane -> agy -p 패인 에러 자동 분석 E2E 검증 ---"
T4_OK=1
ERR_PANE="$(tmux -L "$SOCK" new-window -d -t '=base' -n 'err-test' -c "$REPO_DIR" -P -F '#{pane_id}')"
tmux -L "$SOCK" send-keys -t "$ERR_PANE" "python3 -c 'cfg={\"port\":8080}; print(cfg[\"database_url\"])'" C-m
sleep 1

ASK_JSON="$("${REPO_DIR}/scripts/agy-pane-ask.sh" -L "$SOCK" --target "$ERR_PANE" --lines 40 --model gemini-3.8-flash-low --json)" || T4_OK=0
if [[ "$T4_OK" -eq 1 ]]; then
  ASK_STATUS="$(jq -r '.status // "UNKNOWN"' <<<"$ASK_JSON")"
  ASK_RESP="$(jq -r '.response // ""' <<<"$ASK_JSON")"
  ASK_DUR="$(jq -r '.duration_seconds // 0' <<<"$ASK_JSON")"

  if [[ "$ASK_STATUS" != "SUCCESS" ]] || ! grep -qiE "KeyError|database_url" <<<"$ASK_RESP"; then
    echo "  ASK_STATUS=$ASK_STATUS" >&2
    echo "  ASK_RESP=$ASK_RESP" >&2
    T4_OK=0
  fi
fi

if [[ "$T4_OK" -eq 1 ]]; then
  pass "T4. 패인 에러 캡처 -> agy -p 분석" "status=SUCCESS, KeyError/database_url 정확 진단 (${ASK_DUR}s)"
else
  fail "T4. 패인 에러 캡처 -> agy -p 분석" "agy-pane-ask.sh E2E 분석 실패"
fi

# ------------------------------------------------------------------------------
# T5. agy-title-tmux.sh 실시간 상태 배지 및 창 제목 전이 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T5] agy-title-tmux.sh 상태 배지 실시간 전이 검증 ---"
T5_OK=1
STATE_PANE="$(tmux -L "$SOCK" list-panes -t '=base:1' -F '#{pane_id}' | head -n 1)"

run_title_case() {
  local json="$1" expect_badge_sub="$2" expect_state="$3"
  local title_out badge_out state_out
  title_out="$(AGY_TMUX_SOCKET="$SOCK" AGY_TMUX_NO_NOTIFY=1 TMUX_PANE="$STATE_PANE" "${REPO_DIR}/scripts/agy-title-tmux.sh" <<<"$json")"
  badge_out="$(tmux -L "$SOCK" display-message -p -t "$STATE_PANE" '#{@agy_badge}')"
  state_out="$(tmux -L "$SOCK" display-message -p -t "$STATE_PANE" '#{@agy_state}')"
  if [[ "$badge_out" != *"$expect_badge_sub"* || "$state_out" != "$expect_state" || -z "$title_out" ]]; then
    echo "  전이 실패: title='${title_out}' badge='${badge_out}' (기대포함:'${expect_badge_sub}') state='${state_out}' (기대:'${expect_state}')" >&2
    return 1
  fi
  return 0
}

run_title_case '{"agent_state":"working","workspace":{"project_dir":"/tmp/demo-workspace"},"context_window":{"used_percentage":18.4},"subagents":[{"name":"r1","status":"running"}]}' "작업중 18.4% sub:1" "working" || T5_OK=0
run_title_case '{"agent_state":"tool_use","tool_confirmation_pending":true,"workspace":{"project_dir":"/tmp/demo-workspace"},"context_window":{"used_percentage":21.0}}' "승인대기" "tool_use" || T5_OK=0
run_title_case '{"agent_state":"idle","workspace":{"project_dir":"/tmp/demo-workspace"},"context_window":{"used_percentage":22.5}}' "대기 22.5%" "idle" || T5_OK=0
run_title_case '{"agent_state":"error","workspace":{"project_dir":"/tmp/demo-workspace"}}' "오류" "error" || T5_OK=0

if [[ "$T5_OK" -eq 1 ]]; then
  pass "T5. title 스크립트 -> tmux 상태 배지" "working->승인대기->idle->error 4단계 배지·옵션 즉시 반영 확인"
else
  fail "T5. title 스크립트 -> tmux 상태 배지" "상태 전이 또는 tmux 옵션 반영 실패"
fi

# ------------------------------------------------------------------------------
# T6. agy-hook-tmux.sh (Stop / PostToolUse) JSON 계약 및 tmux 반영 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T6] agy-hook-tmux.sh 훅 JSON 계약 검증 ---"
T6_OK=1
STOP_OUT="$(AGY_TMUX_SOCKET="$SOCK" AGY_TMUX_NO_NOTIFY=1 AGY_TMUX_NO_USAGE_REFRESH=1 TMUX_PANE="$STATE_PANE" "${REPO_DIR}/scripts/agy-hook-tmux.sh" --event stop <<<'{"executionNum":1,"terminationReason":"model_stop","error":"","fullyIdle":true,"workspacePaths":["/tmp/demo-workspace"]}')"
STOP_DEC="$(jq -r '.decision // ""' <<<"$STOP_OUT" 2>/dev/null || echo "INVALID")"
STOP_BADGE="$(tmux -L "$SOCK" display-message -p -t "$STATE_PANE" '#{@agy_badge}')"

POST_OUT="$(AGY_TMUX_SOCKET="$SOCK" AGY_TMUX_NO_NOTIFY=1 TMUX_PANE="$STATE_PANE" "${REPO_DIR}/scripts/agy-hook-tmux.sh" --event post-tool <<<'{"toolCall":{"name":"run_command","args":{"CommandLine":"pytest"}},"stepIdx":3,"error":"exit status 1","workspacePaths":["/tmp/demo-workspace"]}')"
POST_VALID="$(jq -c '.' <<<"$POST_OUT" 2>/dev/null || echo "INVALID")"
POST_BADGE="$(tmux -L "$SOCK" display-message -p -t "$STATE_PANE" '#{@agy_badge}')"

assert_eq "Stop decision" "allow" "$STOP_DEC" || T6_OK=0
assert_eq "PostToolUse JSON" "{}" "$POST_VALID" || T6_OK=0
if [[ "$STOP_BADGE" != *"완료"* || "$POST_BADGE" != *"도구실패:run_command"* ]]; then
  echo "  훅 배지 불일치: STOP='${STOP_BADGE}', POST='${POST_BADGE}'" >&2
  T6_OK=0
fi

if [[ "$T6_OK" -eq 1 ]]; then
  pass "T6. hooks.json (Stop/PostToolUse) 연동" "Stop={'decision':'allow'}, PostToolUse={}, 배지 갱신 확인"
else
  fail "T6. hooks.json (Stop/PostToolUse) 연동" "훅 출력 JSON 계약 또는 tmux 반영 실패"
fi

# ------------------------------------------------------------------------------
# T7. agy-worktree-spawn.sh Git Worktree + 병렬 tmux 창 격리·정리 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T7] Git Worktree + tmux 병렬 창 격리·정리 검증 ---"
T7_OK=1
DEMO_REPO="${TMP_ROOT}/demo-repo"
mkdir -p "$DEMO_REPO"
git -C "$DEMO_REPO" init -q -b main
git -C "$DEMO_REPO" config user.email "verify@local"
git -C "$DEMO_REPO" config user.name "Verify"
echo "hello" > "${DEMO_REPO}/README.md"
git -C "$DEMO_REPO" add README.md
git -C "$DEMO_REPO" commit -q -m "init"

"${REPO_DIR}/scripts/agy-worktree-spawn.sh" create feat-auth --repo "$DEMO_REPO" --session base -L "$SOCK" --cmd "echo AUTH_AGENT" >/dev/null || T7_OK=0
"${REPO_DIR}/scripts/agy-worktree-spawn.sh" create feat-api  --repo "$DEMO_REPO" --session base -L "$SOCK" --cmd "echo API_AGENT"  >/dev/null || T7_OK=0

PATH_AUTH="$(tmux -L "$SOCK" list-panes -t '=base:wt-feat-auth' -F '#{pane_current_path}' | head -n 1)"
PATH_API="$(tmux -L "$SOCK" list-panes -t '=base:wt-feat-api' -F '#{pane_current_path}' | head -n 1)"
BR_AUTH="$(git -C "$PATH_AUTH" branch --show-current)"
BR_API="$(git -C "$PATH_API" branch --show-current)"

if [[ "$PATH_AUTH" == "$PATH_API" || "$BR_AUTH" != "agy/feat-auth" || "$BR_API" != "agy/feat-api" ]]; then
  echo "  격리 실패: PATH_AUTH=$PATH_AUTH($BR_AUTH), PATH_API=$PATH_API($BR_API)" >&2
  T7_OK=0
fi

"${REPO_DIR}/scripts/agy-worktree-spawn.sh" clean feat-auth --repo "$DEMO_REPO" --session base -L "$SOCK" >/dev/null || T7_OK=0
"${REPO_DIR}/scripts/agy-worktree-spawn.sh" clean feat-api  --repo "$DEMO_REPO" --session base -L "$SOCK" >/dev/null || T7_OK=0

if [[ -d "$PATH_AUTH" || -d "$PATH_API" ]]; then
  echo "  정리 실패: worktree 디렉토리가 남아있음" >&2
  T7_OK=0
fi

if [[ "$T7_OK" -eq 1 ]]; then
  pass "T7. Git Worktree 병렬 tmux 에이전트" "2개 독립 worktree/브랜치/창 생성 격리 및 완전 정리 확인"
else
  fail "T7. Git Worktree 병렬 tmux 에이전트" "worktree 병렬 창 생성 또는 정리 실패"
fi

# ------------------------------------------------------------------------------
# T8. agy-save-pane.sh 및 agy-switcher.sh 유틸리티 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T8] 패인 로그 저장 및 에이전트 스위처 검증 ---"
T8_OK=1
SAVED_FILE="$(AGY_TMUX_SOCKET="$SOCK" "${REPO_DIR}/scripts/agy-save-pane.sh" "$ERR_PANE" "$REPO_DIR" 50)"
if [[ ! -f "$SAVED_FILE" ]] || ! grep -q "KeyError" "$SAVED_FILE"; then
  echo "  로그 파일 검증 실패: $SAVED_FILE" >&2
  T8_OK=0
fi
rm -f "$SAVED_FILE"

SWITCH_OUT="$("${REPO_DIR}/scripts/agy-switcher.sh" -L "$SOCK" --list-only)"
if ! grep -q "test-dev:" <<<"$SWITCH_OUT" || ! grep -q "🤖 MAIN" <<<"$SWITCH_OUT"; then
  echo "  스위처 목록 검증 실패: $SWITCH_OUT" >&2
  T8_OK=0
fi

if [[ "$T8_OK" -eq 1 ]]; then
  pass "T8. 패인 로그 저장 & 에이전트 스위처" "로그 캡처 파일 생성(KeyError 포함) 및 전체 세션 배지 목록 확인"
else
  fail "T8. 패인 로그 저장 & 에이전트 스위처" "유틸리티 동작 실패"
fi

# ------------------------------------------------------------------------------
# T9. tmux 백그라운드 패인에서 agy stream-json 2-turn 다중 턴 비동기 실행 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T9] tmux 백그라운드 agy stream-json 다중 턴 검증 ---"
T9_OK=1
STREAM_OUT="${TMP_ROOT}/stream.ndjson"
STREAM_DONE="${TMP_ROOT}/stream.done"
STREAM_PANE="$(tmux -L "$SOCK" new-window -d -t '=base' -n 'stream-bg' -c "$REPO_DIR" -P -F '#{pane_id}')"

cat > "${TMP_ROOT}/run_stream.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' \
  '{"event":"user","message":{"content":"Reply with exactly the token: TMUX_VERIFIED_42"}}' \
  '{"event":"user","message":{"content":"Repeat the exact token you just replied with. Nothing else."}}' \
  | agy --model gemini-3.8-flash-low --input-format stream-json --output-format stream-json \
  > "${STREAM_OUT}" 2>"${TMP_ROOT}/stream.err"
echo \$? > "${STREAM_DONE}"
EOF
chmod +x "${TMP_ROOT}/run_stream.sh"

tmux -L "$SOCK" send-keys -t "$STREAM_PANE" "${TMP_ROOT}/run_stream.sh" C-m

WAITED=0
while [[ ! -f "$STREAM_DONE" && "$WAITED" -lt 60 ]]; do
  sleep 1
  WAITED=$((WAITED + 1))
done

if [[ ! -f "$STREAM_DONE" ]]; then
  echo "  타임아웃(60s): stream-json 실행 미완료" >&2
  T9_OK=0
else
  EXIT_CODE="$(cat "$STREAM_DONE")"
  TURN2_RES="$(jq -rc 'select(.event=="result" and .result.num_turns==2) | .result' "$STREAM_OUT" 2>/dev/null | tail -n 1 || true)"
  if [[ -z "$TURN2_RES" ]]; then
    TURN2_RES='{}'
  fi
  T2_STATUS="$(jq -r '.status // "MISSING"' <<<"$TURN2_RES")"
  T2_RESP="$(jq -r '.response // ""' <<<"$TURN2_RES")"
  if [[ "$EXIT_CODE" != "0" || "$T2_STATUS" != "SUCCESS" || "$T2_RESP" != *"TMUX_VERIFIED_42"* ]]; then
    echo "  EXIT=$EXIT_CODE STATUS=$T2_STATUS RESP=$T2_RESP" >&2
    cat "${TMP_ROOT}/stream.err" >&2 || true
    T9_OK=0
  fi
fi

if [[ "$T9_OK" -eq 1 ]]; then
  pass "T9. 백그라운드 stream-json 2턴 유지" "exit=0, num_turns=2, 컨텍스트 토큰(TMUX_VERIFIED_42) 기억 확인 (${WAITED}s)"
else
  fail "T9. 백그라운드 stream-json 2턴 유지" "다중 턴 stream-json 백그라운드 실행 검증 실패"
fi

# ------------------------------------------------------------------------------
# T10. 초간단 'at' 명령어 & 한글 메뉴(F1/Ctrl+b m/클릭) E2E 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T10] 초간단 'at' 명령어 및 한글 메뉴(F1/클릭) 검증 ---"
T10_OK=1

# 1타 키(F1, F2) 및 상태바 클릭(MouseDown1StatusRight), prefix+m 바인딩 검증
ROOT_KEYS="$(tmux -L "$SOCK" list-keys -T root)"
PREF_KEYS="$(tmux -L "$SOCK" list-keys -T prefix)"
grep -Fq "F1" <<<"$ROOT_KEYS" || { echo "  F1 바인딩 누락" >&2; T10_OK=0; }
grep -Fq "F2" <<<"$ROOT_KEYS" || { echo "  F2 바인딩 누락" >&2; T10_OK=0; }
grep -Fq "MouseDown1StatusRight" <<<"$ROOT_KEYS" || { echo "  MouseDown1StatusRight 바인딩 누락" >&2; T10_OK=0; }
grep -Fq " m " <<<"$PREF_KEYS" || { echo "  prefix+m 바인딩 누락" >&2; T10_OK=0; }

# at 기본 2칸 실행, 중복 방지, list, stop 검증
AT_DIR="${TMP_ROOT}/easy-proj"
mkdir -p "$AT_DIR"
AT_OUT1="$("${REPO_DIR}/bin/at" -L "$SOCK" -d --cmd "sleep 20" "$AT_DIR")"
AT_OUT2="$("${REPO_DIR}/bin/at" -L "$SOCK" -d --cmd "sleep 20" "$AT_DIR")"
AT_PANES="$(tmux -L "$SOCK" list-panes -t '=agy-easy-proj:작업실' | wc -l | tr -d ' ')"
AT_LIST="$("${REPO_DIR}/bin/at" -L "$SOCK" list)"

assert_eq "at 생성" "CREATED:agy-easy-proj" "$AT_OUT1" || T10_OK=0
assert_eq "at 재접속" "EXISTING:agy-easy-proj" "$AT_OUT2" || T10_OK=0
assert_eq "at 기본 2칸" "2" "$AT_PANES" || T10_OK=0
grep -Fq "agy-easy-proj" <<<"$AT_LIST" || { echo "  at list 누락" >&2; T10_OK=0; }

# 한글 메뉴 액션 직접 실행 테스트 (split-shell 추가 -> 패인 3개로 증가 확인)
AT_PANE1="$(tmux -L "$SOCK" list-panes -t '=agy-easy-proj:작업실' -F '#{pane_id}' | head -n 1)"
MENU_LIST="$("${REPO_DIR}/scripts/agy-menu.sh" -L "$SOCK" --target "$AT_PANE1" --list-only)"
grep -Fq "에러 해결" <<<"$MENU_LIST" || { echo "  한글 메뉴 목록 누락" >&2; T10_OK=0; }
"${REPO_DIR}/scripts/agy-menu.sh" -L "$SOCK" --target "$AT_PANE1" --run split-shell >/dev/null || T10_OK=0
AT_PANES_AFTER="$(tmux -L "$SOCK" list-panes -t '=agy-easy-proj:작업실' | wc -l | tr -d ' ')"
assert_eq "메뉴 터미널 추가" "3" "$AT_PANES_AFTER" || T10_OK=0

# 실제 PTY로 '-d' 없이 at 실행 -> attach-session 실제 클라이언트 연결 및 Ctrl+b d detach 검증
PTY_OK=1
python3 - "$SOCK" "$AT_DIR" <<'PYEOF' || PTY_OK=0
import os, pty, select, subprocess, sys, time, termios, struct, fcntl

sock, target_dir = sys.argv[1], sys.argv[2]
master, slave = pty.openpty()
# 터미널 크기 설정 (140x40)
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 140, 0, 0))
env = os.environ.copy()
has_kitty = subprocess.run(["infocmp", "xterm-kitty"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
env["TERM"] = "xterm-kitty" if has_kitty else "xterm-256color"
env.pop("TMUX", None)

def make_ctty():
    os.setsid()
    try:
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)
    except OSError:
        pass

proc = subprocess.Popen(
    ["at", "-L", sock, "--cmd", "sleep 20", target_dir],
    stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True,
    preexec_fn=make_ctty
)
os.close(slave)

attached = False
for _ in range(20):
    time.sleep(0.25)
    # 출력 버퍼 드레인 (macOS PTY EOF는 OSError 대신 b"" 반환하므로 반드시 break)
    while select.select([master], [], [], 0)[0]:
        try:
            data = os.read(master, 4096)
            if not data:
                break
        except OSError:
            break
    out = subprocess.run(["tmux", "-L", sock, "list-clients"], capture_output=True, text=True)
    if "agy-easy-proj" in out.stdout:
        attached = True
        break
    if proc.poll() is not None:
        break

if not attached:
    proc.terminate()
    os.close(master)
    sys.exit(1)

# Ctrl+b 누르고 d 로 실제 detach 테스트
os.write(master, b"\x02")
time.sleep(0.1)
os.write(master, b"d")
for _ in range(20):
    if proc.poll() is not None:
        break
    while select.select([master], [], [], 0.05)[0]:
        try:
            data = os.read(master, 4096)
            if not data:
                break
        except OSError:
            break
    time.sleep(0.1)

os.close(master)
sys.exit(0 if proc.poll() == 0 else 2)
PYEOF
if [[ "$PTY_OK" -ne 1 ]]; then
  echo "  실제 PTY attach/detach 검증 실패" >&2
  T10_OK=0
fi

# at stop 종료 확인
"${REPO_DIR}/bin/at" -L "$SOCK" stop agy-easy-proj >/dev/null || T10_OK=0
if tmux -L "$SOCK" has-session -t '=agy-easy-proj' 2>/dev/null; then
  echo "  at stop 후 세션이 남아있음" >&2
  T10_OK=0
fi

if [[ "$T10_OK" -eq 1 ]]; then
  pass "T10. 초간단 'at' & 한글 메뉴(F1/클릭)" "at 2칸생성/재접속/목록/종료, F1/F2/클릭 바인딩, 한글메뉴 액션 정상"
else
  fail "T10. 초간단 'at' & 한글 메뉴(F1/클릭)" "간편 모드 또는 한글 메뉴 검증 실패"
fi

# ------------------------------------------------------------------------------
# T11. at 퍼미션·임의 agy 옵션 자유 전달 & AGY_DEFAULT_OPTS 실환경 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T11] at 퍼미션·임의 agy 추가 옵션 전달 검증 ---"
T11_OK=1

C1="$(at --dry-print-cmd --dangerously-skip-permissions)"
C2="$(at --dry-print-cmd --mode auto --sandbox)"
C3="$(at --dry-print-cmd y -c --model gemini-4-neon-high)"
C4="$(at --dry-print-cmd 2 /tmp -- --mode accept-edits --add-dir /tmp)"
C5="$(at --dry-print-cmd -- -i "hello world don't break")"
C6="$(AGY_DEFAULT_OPTS="--mode plan --sandbox" at --dry-print-cmd)"

assert_eq "직접 퍼미션 플래그" "agy --dangerously-skip-permissions" "$C1" || T11_OK=0
assert_eq "auto+sandbox" "agy --mode auto --sandbox" "$C2" || T11_OK=0
assert_eq "y+c+model 조합" "agy --dangerously-skip-permissions -c --model gemini-4-neon-high" "$C3" || T11_OK=0
assert_eq "2+경로+-- 조합" "agy --mode accept-edits --add-dir /tmp" "$C4" || T11_OK=0
grep -Fq -- "-i" <<<"$C5" && grep -Fq "hello" <<<"$C5" || { echo "  공백/따옴표 이스케이프 실패: $C5" >&2; T11_OK=0; }
assert_eq "AGY_DEFAULT_OPTS" "agy --mode plan --sandbox" "$C6" || T11_OK=0

# 실제 tmux 패인에서 at --mode plan --sandbox 로 실제 agy 기동 검증
OPT_DIR="${TMP_ROOT}/opt-test"
mkdir -p "$OPT_DIR"
at -L "$SOCK" -d "$OPT_DIR" --mode plan --sandbox >/dev/null || T11_OK=0
OPT_PANE="$(tmux -L "$SOCK" list-panes -t '=agy-opt-test:작업실' -F '#{pane_id}' | head -n 1)"
OPT_ALIVE=0
for _ in $(seq 1 16); do
  sleep 0.5
  PCMD="$(tmux -L "$SOCK" display-message -p -t "$OPT_PANE" '#{pane_current_command}')"
  if [[ "$PCMD" == "agy" ]]; then
    OPT_ALIVE=1
    break
  fi
done
# 크로스 플랫폼(Linux/macOS) 호환 ps 조회로 실제 자식 agy 커맨드라인 확인
OPT_PID="$(tmux -L "$SOCK" display-message -p -t "$OPT_PANE" '#{pane_pid}')"
CHILD_CMDLINE="$(ps -eo ppid=,args= 2>/dev/null | awk -v p="$OPT_PID" '$1==p && $0 ~ /agy/ {$1=""; print; exit}' || true)"
if [[ "$OPT_ALIVE" -ne 1 ]] || ! grep -Fq -- "--mode plan" <<<"$CHILD_CMDLINE" || ! grep -Fq -- "--sandbox" <<<"$CHILD_CMDLINE"; then
  echo "  실기동 인자 검증 실패: ALIVE=$OPT_ALIVE CMDLINE='$CHILD_CMDLINE'" >&2
  T11_OK=0
fi
at -L "$SOCK" stop agy-opt-test >/dev/null || true

if [[ "$T11_OK" -eq 1 ]]; then
  pass "T11. at 퍼미션·임의 agy 옵션 전달" "직접플래그/--/조합/기본옵션 + 실제 프로세스(--mode plan --sandbox) 확인"
else
  fail "T11. at 퍼미션·임의 agy 옵션 전달" "옵션 파싱 또는 실기동 검증 실패"
fi

# ------------------------------------------------------------------------------
# T12. F3/F4 1타 키·신규 바인딩 + 컨텍스트 80% 정리권장 배지 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T12] F3/F4 1타 키·신규 바인딩 및 80% 컨텍스트 경고 검증 ---"
T12_OK=1
R_KEYS="$(tmux -L "$SOCK" list-keys -T root)"
P_KEYS="$(tmux -L "$SOCK" list-keys -T prefix)"
grep -Fq "F3" <<<"$R_KEYS" || { echo "  F3 바인딩 누락" >&2; T12_OK=0; }
grep -Fq "F4" <<<"$R_KEYS" || { echo "  F4 바인딩 누락" >&2; T12_OK=0; }
grep -Fq " P " <<<"$P_KEYS" || { echo "  prefix+P 바인딩 누락" >&2; T12_OK=0; }
grep -Fq " ! " <<<"$P_KEYS" || { echo "  prefix+! 바인딩 누락" >&2; T12_OK=0; }
grep -Fq " T " <<<"$P_KEYS" || { echo "  prefix+T 바인딩 누락" >&2; T12_OK=0; }

# 85.4% 컨텍스트 경고 배지 확인
WARN_TITLE="$(AGY_TMUX_SOCKET="$SOCK" AGY_TMUX_NO_NOTIFY=1 TMUX_PANE="$STATE_PANE" "${REPO_DIR}/scripts/agy-title-tmux.sh" <<<'{"agent_state":"working","workspace":{"project_dir":"/tmp/demo-workspace"},"context_window":{"used_percentage":85.4}}')"
WARN_BADGE="$(tmux -L "$SOCK" display-message -p -t "$STATE_PANE" '#{@agy_badge}')"
if [[ "$WARN_TITLE" != *"정리권장"* || "$WARN_BADGE" != *"85.4% ⚠️정리권장"* ]]; then
  echo "  80% 경고 배지 실패: title='$WARN_TITLE' badge='$WARN_BADGE'" >&2
  T12_OK=0
fi

if [[ "$T12_OK" -eq 1 ]]; then
  pass "T12. F3/F4·신규키 & 80% 컨텍스트 경고" "F3/F4/P/!/T 바인딩 + 85.4% '⚠️정리권장' 자동 배지 확인"
else
  fail "T12. F3/F4·신규키 & 80% 컨텍스트 경고" "신규 바인딩 또는 컨텍스트 경고 실패"
fi

# ------------------------------------------------------------------------------
# T13. PC 재부팅 대비 작업실 저장(at save) & 복원(at restore) E2E 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T13] 작업실 스냅샷 저장(at save) 및 재부팅 복원(at restore) 검증 ---"
T13_OK=1
SNAP_SOCK="agy-snap-$$"
SNAP_FILE="${TMP_ROOT}/snapshot.json"
SNAP_DIR="${TMP_ROOT}/snap-proj"
mkdir -p "$SNAP_DIR"
trap 'tmux -L "$SNAP_SOCK" kill-server >/dev/null 2>&1 || true; cleanup' EXIT

at -L "$SNAP_SOCK" -d --cmd "sleep 30" "$SNAP_DIR" >/dev/null || T13_OK=0
AGY_TMUX_STATE_FILE="$SNAP_FILE" at -L "$SNAP_SOCK" save >/dev/null || T13_OK=0
# 재부팅 시뮬레이션: tmux 서버 완전 종료
tmux -L "$SNAP_SOCK" kill-server >/dev/null 2>&1 || true
sleep 0.3

# 복원 실행 (검증 시 실제 agy 대신 echo 마커로 복원 커맨드 실행 여부 확인)
AGY_TMUX_STATE_FILE="$SNAP_FILE" "${REPO_DIR}/scripts/agy-session-state.sh" restore -L "$SNAP_SOCK" --test-agy-cmd "echo RESTORED_AGY_CONTINUE" >/dev/null || T13_OK=0
sleep 0.5
REST_PANES="$(tmux -L "$SNAP_SOCK" list-panes -t '=agy-snap-proj:작업실' -F '#{pane_id}' | wc -l | tr -d ' ' || echo 0)"
REST_P0="$(tmux -L "$SNAP_SOCK" list-panes -t '=agy-snap-proj:작업실' -F '#{pane_id}' | head -n 1)"
REST_CAP="$(tmux -L "$SNAP_SOCK" capture-pane -p -t "$REST_P0" || true)"
tmux -L "$SNAP_SOCK" kill-server >/dev/null 2>&1 || true

if [[ "$REST_PANES" != "2" ]] || ! grep -Fq "RESTORED_AGY_CONTINUE" <<<"$REST_CAP"; then
  echo "  복원 실패: REST_PANES=$REST_PANES CAP=$REST_CAP" >&2
  T13_OK=0
fi

if [[ "$T13_OK" -eq 1 ]]; then
  pass "T13. 재부팅 대비 작업실 저장/복원" "save->kill-server->restore 2칸 구조 및 agy 자동 재실행 확인"
else
  fail "T13. 재부팅 대비 작업실 저장/복원" "스냅샷 저장 또는 복원 실패"
fi

# ------------------------------------------------------------------------------
# T14. 승인대기 자동 점프(Ctrl+b !) & 터미널->제미나이 직송(Ctrl+b P) 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T14] 승인대기 자동 점프 & 터미널->제미나이 로그 직송 검증 ---"
T14_OK=1
# test-dev 세션의 첫 패인을 승인대기 상태로 마킹 후 점프 타겟 확인
DEV_P0="$(tmux -L "$SOCK" list-panes -t '=test-dev:main' -F '#{pane_id}' | head -n 1)"
DEV_P1="$(tmux -L "$SOCK" list-panes -t '=test-dev:main' -F '#{pane_id}' | sed -n '2p')"
tmux -L "$SOCK" set-option -p -t "$DEV_P0" @agy_confirm "true"
tmux -L "$SOCK" set-option -p -t "$DEV_P0" @agy_state "tool_use"
JUMP_RES="$("${REPO_DIR}/scripts/agy-jump-waiting.sh" -L "$SOCK" --dry-run)"
if [[ "$JUMP_RES" != "JUMP:test-dev:${DEV_P0}:tool_use:true" ]]; then
  echo "  승인대기 점프 실패: $JUMP_RES" >&2
  T14_OK=0
fi
tmux -L "$SOCK" set-option -p -t "$DEV_P0" @agy_confirm "false"

# 오른쪽 터미널(DEV_P1)에 테스트 출력 생성 후 왼쪽(DEV_P0)으로 직송 테스트
tmux -L "$SOCK" send-keys -t "$DEV_P1" "echo SEND_TO_AGY_MARKER_999" C-m
sleep 0.5
SENT_FILE="$("${REPO_DIR}/scripts/agy-send-to-agy.sh" -L "$SOCK" --target "$DEV_P1" --lines 30)" || T14_OK=0
ACTIVE_AFTER="$(tmux -L "$SOCK" display-message -p -t '=test-dev:main' '#{pane_id}')"
if [[ ! -f "$SENT_FILE" ]] || ! grep -Fq "SEND_TO_AGY_MARKER_999" "$SENT_FILE" || [[ "$ACTIVE_AFTER" != "$DEV_P0" ]]; then
  echo "  직송 실패: FILE=$SENT_FILE ACTIVE=$ACTIVE_AFTER (기대:$DEV_P0)" >&2
  T14_OK=0
fi
rm -f "$SENT_FILE"

if [[ "$T14_OK" -eq 1 ]]; then
  pass "T14. 승인대기 점프 & 터미널->제미나이 직송" "승인대기 최우선 탐지 + 로그 캡처·직송·포커스 자동 전환 확인"
else
  fail "T14. 승인대기 점프 & 터미널->제미나이 직송" "점프 또는 로그 직송 실패"
fi

# ------------------------------------------------------------------------------
# T15. 실시간 화면 녹화 토글(pipe-pane) & 프로젝트 순간이동(at go) 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T15] 실시간 녹화 토글(🔴REC) & 프로젝트 목록(at go) 검증 ---"
T15_OK=1
REC_DIR="${TMP_ROOT}/rec-logs"
REC_START="$("${REPO_DIR}/scripts/agy-log-toggle.sh" -L "$SOCK" --target "$DEV_P1" --dir "$REC_DIR")"
REC_BADGE="$(tmux -L "$SOCK" display-message -p -t "$DEV_P1" '#{@agy_rec}')"
tmux -L "$SOCK" send-keys -t "$DEV_P1" "echo LIVE_PIPE_RECORDING_777" C-m
sleep 0.6
REC_STOP="$("${REPO_DIR}/scripts/agy-log-toggle.sh" -L "$SOCK" --target "$DEV_P1" --dir "$REC_DIR")"
REC_FILE="${REC_START#STARTED:}"
REC_BADGE_AFTER="$(tmux -L "$SOCK" display-message -p -t "$DEV_P1" '#{@agy_rec}')"

if [[ "$REC_BADGE" != "🔴REC" || -n "$REC_BADGE_AFTER" || ! -f "$REC_FILE" ]] || ! grep -Fq "LIVE_PIPE_RECORDING_777" "$REC_FILE"; then
  echo "  녹화 검증 실패: START=$REC_START STOP=$REC_STOP BADGE=$REC_BADGE->$REC_BADGE_AFTER" >&2
  T15_OK=0
fi

GO_LIST="$(at -L "$SOCK" go --list-projects)"
if ! grep -Fq "🟢 [실행중]" <<<"$GO_LIST" || ! grep -Fq "📁 [폴더]" <<<"$GO_LIST"; then
  echo "  at go 목록 실패: $GO_LIST" >&2
  T15_OK=0
fi

if [[ "$T15_OK" -eq 1 ]]; then
  pass "T15. 실시간 녹화 토글 & at go 순간이동" "pipe-pane 녹화/중지(🔴REC)·로그기록 + 실행중/프로젝트 목록 확인"
else
  fail "T15. 실시간 녹화 토글 & at go 순간이동" "녹화 또는 프로젝트 목록 실패"
fi

# ------------------------------------------------------------------------------
# T16. 2줄 반응형 상세 상태바(방안 B) · 게이지 · 카운트다운 · 하이브리드 캐시 · 세션 토큰 검증
# ------------------------------------------------------------------------------
echo ""
echo "--- [T16] 2줄 반응형 상세 사용량(게이지/카운트다운/토큰/하이브리드) 검증 ---"
T16_OK=1
OPT_STATUS="$(tmux -L "$SOCK" show-options -gv status)"
OPT_SF1="$(tmux -L "$SOCK" show-options -gv 'status-format[1]')"
assert_eq "status 2줄" "2" "$OPT_STATUS" || T16_OK=0
grep -Fq "agy-usage-status.sh --width" <<<"$OPT_SF1" || { echo "  status-format[1] 반응형 스크립트 누락" >&2; T16_OK=0; }
grep -Fq "@agy_sess_ctx" <<<"$OPT_SF1" || { echo "  status-format[1] 세션 컨텍스트 표시 누락" >&2; T16_OK=0; }
grep -Fq "range=right" <<<"$OPT_SF1" || { echo "  status-format[1] 우측 클릭 range 누락" >&2; T16_OK=0; }
grep -Fq " U " <<<"$P_KEYS" || { echo "  prefix+U 바인딩 누락" >&2; T16_OK=0; }

# 1) 반응형 3단계 폭 + 3단계 색상 경고 + 10칸/5칸 게이지 바 검증 (크로스 플랫폼 python3 시각 생성)
FUTURE_5H="$(python3 -c 'from datetime import datetime,timezone,timedelta; print((datetime.now(timezone.utc)+timedelta(hours=3,minutes=10)).strftime("%Y-%m-%dT%H:%M:%SZ"))')"
FUTURE_WK="$(python3 -c 'from datetime import datetime,timezone,timedelta; print((datetime.now(timezone.utc)+timedelta(days=5,hours=12)).strftime("%Y-%m-%dT%H:%M:%SZ"))')"
TSV_WARN="$(printf 'Gemini Models\tWeekly Limit Remaining\t35%%\t%s\nGemini Models\tFive Hour Limit Remaining\t12%%\t%s\nClaude and GPT models\tFive Hour Limit Remaining\t88%%\t%s\n' "$FUTURE_WK" "$FUTURE_5H" "$FUTURE_5H")"

OUT_FULL="$("${REPO_DIR}/scripts/agy-usage-status.sh" --parse-tsv --width 249 <<<"$TSV_WARN")"
OUT_MID="$("${REPO_DIR}/scripts/agy-usage-status.sh" --parse-tsv --width 140 <<<"$TSV_WARN")"
OUT_MINI="$("${REPO_DIR}/scripts/agy-usage-status.sh" --parse-tsv --width 100 <<<"$TSV_WARN")"

grep -Fq "#f7768e" <<<"$OUT_FULL" && grep -Fq "#e0af68" <<<"$OUT_FULL" && grep -Fq "█" <<<"$OUT_FULL" && grep -Fq "░" <<<"$OUT_FULL" && grep -Fq "3P" <<<"$OUT_FULL" && grep -Fq "[Pro]" <<<"$OUT_FULL" || { echo "  풀상세 렌더링 실패: $OUT_FULL" >&2; T16_OK=0; }
grep -Fq "█" <<<"$OUT_MID" && grep -Fq "3P" <<<"$OUT_MID" || { echo "  중간폭 렌더링 실패: $OUT_MID" >&2; T16_OK=0; }
! grep -Fq "█" <<<"$OUT_MINI" && grep -Fq "5h:" <<<"$OUT_MINI" || { echo "  컴팩트 렌더링 실패: $OUT_MINI" >&2; T16_OK=0; }

# 2) 하이브리드 0ms 실시간 페이로드 인제스트 + 세션 단위 모델/토큰 유지(다른 패인에서도 조회) 검증
USAGE_CACHE="${TMP_ROOT}/usage-cache"
RICH_PAYLOAD="$(jq -cn --arg r5 "$FUTURE_5H" --arg rw "$FUTURE_WK" '{
  plan_tier: "Google AI Pro",
  model: { id: "Gemini 4 Neon (XHigh)", display_name: "Gemini 4 Neon (XHigh)" },
  agent_state: "idle",
  workspace: { project_dir: "/tmp/demo-workspace" },
  context_window: {
    total_input_tokens: 15093, total_output_tokens: 133, context_window_size: 1048576,
    used_percentage: 1.44, current_usage: { cache_read_input_tokens: 4200 }
  },
  quota: {
    "gemini-5h": { remaining_fraction: 0.724, reset_time: $r5 },
    "gemini-weekly": { remaining_fraction: 0.795, reset_time: $rw },
    "3p-5h": { remaining_fraction: 1.0, reset_time: "1970-01-01T00:00:00Z" },
    "3p-weekly": { remaining_fraction: 1.0, reset_time: "1970-01-01T00:00:00Z" }
  }
}')"
AGY_TMUX_SOCKET="$SOCK" AGY_TMUX_NO_NOTIFY=1 AGY_USAGE_CACHE_DIR="$USAGE_CACHE" TMUX_PANE="$DEV_P0" \
  "${REPO_DIR}/scripts/agy-title-tmux.sh" <<<"$RICH_PAYLOAD" >/dev/null

# 다른 패인(DEV_P1 오른쪽 터미널)에서 조회해도 세션 모델·컨텍스트가 유지되어야 함!
SESS_M="$(tmux -L "$SOCK" display-message -p -t "$DEV_P1" '#{@agy_sess_model}')"
SESS_C="$(tmux -L "$SOCK" display-message -p -t "$DEV_P1" '#{@agy_sess_ctx}')"
LIVE_INGEST="$("${REPO_DIR}/scripts/agy-usage-status.sh" -L "$SOCK" --cache-dir "$USAGE_CACHE" --ttl 600 --width 249)"
if [[ "$SESS_M" != *"Gemini 4 Neon"* || "$SESS_C" != *"15.2K/1.0M(1.4%)"* || "$LIVE_INGEST" != *"72.4%"* || "$LIVE_INGEST" != *"79.5%"* ]]; then
  echo "  하이브리드/세션토큰 실패: M='$SESS_M' C='$SESS_C' INGEST='$LIVE_INGEST'" >&2
  T16_OK=0
fi

# 3) 실제 agy -p /usage + --detail 대시보드 정상 출력 검증
DETAIL_OUT="$("${REPO_DIR}/scripts/agy-usage-status.sh" --detail -L "$SOCK" --cache-dir "$USAGE_CACHE")"
if ! grep -Fq "Gemini 5시간" <<<"$DETAIL_OUT" || ! grep -Fq "Gemini 주간" <<<"$DETAIL_OUT" || ! grep -Fq "AI 추가 크레딧" <<<"$DETAIL_OUT"; then
  echo "  상세 대시보드 검증 실패: $DETAIL_OUT" >&2
  T16_OK=0
fi

if [[ "$T16_OK" -eq 1 ]]; then
  pass "T16. 2줄 상세 사용량·게이지·토큰·대시보드" "3단계 폭 반응형, 0ms 소수점(72.4%/79.5%), 세션토큰 유지, --detail 확인"
else
  fail "T16. 2줄 상세 사용량·게이지·토큰·대시보드" "상세 사용량 렌더링 또는 하이브리드 캐시 검증 실패"
fi

# ------------------------------------------------------------------------------
# T17. 크로스 플랫폼 호환성 (Linux/macOS Bash 3.2/Windows) 및 개인경로 유출 0건 감사
# ------------------------------------------------------------------------------
echo ""
echo "--- [T17] 크로스 플랫폼(Linux/macOS/Windows) 호환성 & 보안 감사 ---"
T17_OK=1

# 1) 금지된 Linux/Bash4+ 전용 문법(mapfile, readlink -f, flock, sed -u)이 코드에 없는지 전수 검사
BAD_SYNTAX="$(grep -rnE '\bmapfile\b|readlink -f|\bflock\b|sed -u' "${REPO_DIR}/bin" "${REPO_DIR}/scripts" "${REPO_DIR}/install.sh" 2>/dev/null | grep -v '^[[:space:]]*#' | grep -v '# - macOS' | grep -v '# 크로스 플랫폼' || true)"
if [[ -n "$BAD_SYNTAX" ]]; then
  echo "  비호환 문법 발견:" >&2
  echo "$BAD_SYNTAX" >&2
  T17_OK=0
fi

# 2) 하드코딩된 개인 홈/마운트 경로 유출 0건 전수 검사 (코드·설정·문서 전체)
LEAK_CHECK="$(grep -rnE '/home/[a-zA-Z0-9_-]+/|/Users/[a-zA-Z0-9_-]+/|/mnt/[A-Za-z0-9_-]+/' "${REPO_DIR}/bin" "${REPO_DIR}/scripts" "${REPO_DIR}/config" "${REPO_DIR}/tmux.conf" "${REPO_DIR}/install.sh" "${REPO_DIR}/windows" "${REPO_DIR}/README.md" "${REPO_DIR}/EASY_GUIDE.md" "${REPO_DIR}/REPORT.md" 2>/dev/null || true)"
if [[ -n "$LEAK_CHECK" ]]; then
  echo "  개인 경로 유출 발견:" >&2
  echo "$LEAK_CHECK" >&2
  T17_OK=0
fi

# 3) _agy-platform.sh 공용 헬퍼 단위 테스트 (경로 해석, UTC->Epoch->로컬 포맷, POSIX 원자 락, 타임아웃)
PLATFORM_TEST="$(bash -c '
  set -euo pipefail
  source "'"${REPO_DIR}"'/scripts/_agy-platform.sh"
  os="$(agy_detect_os)"
  [[ "$os" =~ ^(linux|macos|wsl|msys)$ ]]
  ep="$(agy_iso_to_epoch "2026-12-04T04:34:47Z")"
  [[ "$ep" -eq 1796358887 ]]
  fmt="$(agy_format_epoch_local "$ep" "%Y")"
  [[ "$fmt" == "2026" ]]
  lk="'"${TMP_ROOT}"'/plat-lock.d"
  agy_acquire_lock "$lk" 60
  ! agy_acquire_lock "$lk" 60
  agy_release_lock "$lk"
  agy_acquire_lock "$lk" 60
  agy_release_lock "$lk"
  out="$(agy_run_timeout 5 echo OK_TIMEOUT)"
  [[ "$out" == "OK_TIMEOUT" ]]
  echo "PLAT_OK:$os"
')" || T17_OK=0

if [[ "$T17_OK" -eq 1 ]]; then
  pass "T17. 크로스 플랫폼 호환성 & 보안 감사" "Bash3.2/macOS/WSL 호환 0결함, 개인경로 유출 0건, 헬퍼 통과(${PLATFORM_TEST})"
else
  fail "T17. 크로스 플랫폼 호환성 & 보안 감사" "비호환 구문·개인경로 유출 또는 헬퍼 검증 실패"
fi

# ------------------------------------------------------------------------------
# 최종 요약
# ------------------------------------------------------------------------------
echo ""
echo "========================================================================"
echo " 검증 완료: 통과 ${PASS_COUNT}건 / 실패 ${FAIL_COUNT}건"
echo "========================================================================"
if [[ "$FAIL_COUNT" -gt 0 ]]; then
  exit 1
fi
