# agy-tmux 기술 설계 및 실환경 E2E 검증 보고서

- **최종 갱신일**: 2026-11-29
- **검증 환경**: Arch Linux (rolling) · Hyprland (Wayland) · kitty · `tmux 3.8` · `Antigravity CLI (agy) v1.5.17`
- **지원 플랫폼**: Linux (Wayland/X11) · macOS (Homebrew, Bash 3.2+ 호환) · Windows (WSL2 / MSYS2)
- **GitHub 저장소**: `https://github.com/kimjiho680629/agy-tmux`

---

## 1. 핵심 설계 근거

### 1-1. `tmux 3.2 ~ 3.8+` 호환 및 `agy` 최적화 설정 (`tmux.conf`)
- **확장 키 & 패스스루**: `extended-keys on`(3.2+), `extended-keys-format csi-u`(3.5+), `allow-passthrough on`(3.3+), `focus-events on`, `escape-time 10`을 버전 분기(`%if`)로 안전하게 적용해 `Shift+Enter`, `Shift+Tab`, `Esc` 즉시 중단, OSC 알림·하이퍼링크·클립보드를 손실 없이 전달합니다.
- **멀티 터미널 지원**: `xterm-kitty`, `xterm-ghostty`, `wezterm`, `alacritty`, `xterm-256color`(iTerm2·Windows Terminal), `tmux-256color`의 `terminal-features`를 모두 등록했습니다.
- **스크롤백 보존**: `history-limit 50000` + `agy` 공식 권장값 `altScreenMode: "never"`, `clearScrollbackOnResize: false`로 리사이즈 시 출력 손실을 방지합니다.
- **단축키 무충돌 설계**: `agy`의 `Ctrl+a`(줄 맨 앞), `Alt+J/S/X/M`(서브에이전트/Swarm), `F5`/`F6`(음성)과 충돌을 피해 `Prefix=Ctrl+b`, 1타 키=`F1`~`F4`, 패인 이동=`prefix + h/j/k/l`을 채택했습니다.

### 1-2. 하이브리드 0ms 상세 사용량 엔진 (`agy-usage-status.sh` + `agy-title-tmux.sh`)
- `agy -p /usage` 실측 소요 시간은 약 3.8초이므로 상태바에서 동기 호출하지 않고 **비동기 캐시(`/tmp/agy-tmux-usage-$UID/state.json`)** 구조를 적용했습니다.
- 대화 중에는 `agy`가 `title` 커스텀 스크립트로 전달하는 실시간 JSON(`.quota`, `.context_window`, `.model`, `.plan_tier`)을 0ms로 캐시에 반영해 **소수점 1자리 정밀도 + 추가 네트워크 호출 0회**를 달성했습니다.
- 리셋 카운트다운은 UTC ISO 시각과 현재 Epoch 차이로 매 렌더링마다 로컬 계산하며, 터미널 폭(`client_width`)에 따라 `>=170` 풀 상세(10칸 게이지) / `125~169` 중간(5칸 게이지) / `<125` 컴팩트 3단계 반응형으로 출력합니다.

### 1-3. 크로스 플랫폼(Linux · macOS · Windows) 호환 설계
- 공용 라이브러리 [`scripts/_agy-platform.sh`](scripts/_agy-platform.sh)로 OS별 비호환 요소(GNU `readlink -f`, GNU `date -d`, `flock`, `timeout`, Bash 4+ `mapfile`, GNU `sed -u`, `wl-copy`, `notify-send`)를 전면 추상화했습니다.
- 표준 경로 `~/.local/share/agy-tmux` 링크 방식을 도입해 어느 디렉토리에 `git clone`하더라도 동일하게 작동하며, Windows 사용자를 위해 WSL2 원클릭 설치기([`windows/install-wsl.ps1`](windows/install-wsl.ps1))와 CMD/PowerShell 래퍼([`windows/at.cmd`](windows/at.cmd))를 제공합니다.

---

## 2. 검증 과정에서 발견·수정한 실제 결함 기록 (5건)

1. **`agy-title-tmux.sh` 빈 필드 밀림 버그**: `IFS=$'\t' read`에서 빈 JSON 필드의 연속 탭(`\t\t`)이 합쳐져 후속 필드(`subagents`)가 누락되던 문제를 줄 단위 배열 파싱으로 수정.
2. **`agy-hook-tmux.sh` 오탐 버그**: 동일한 연속 탭 병합으로 정상 `Stop` 종료가 `❌ 오류`로 표시되던 결함을 줄 단위 배열 파싱으로 수정.
3. **`verify.sh` T9 확장 구문 오류**: `${TURN2_RES:-{}}`의 중괄호 조기 종료로 JSON 파싱 에러가 나던 구문을 명시적 분기로 수정.
4. **전역 심볼릭 링크 경로 해석 버그**: `~/.local/bin/at`을 다른 폴더에서 실행 시 `REPO_DIR`이 `~/.local`로 잡히던 문제를 POSIX 심볼릭 링크 끝단 추적(`agy_resolve_path`)으로 수정.
5. **`at` / `agy-tmux` 화면 접속 실패 버그 (`exec tmux_cmd`)**: Bash 함수에 `exec`를 직접 호출해 attach 직전 실패하던 문제를 내부에서 실제 `exec tmux`를 실행하는 `exec_tmux` 함수로 교체하고, 실제 가상 터미널(PTY, `TERM=xterm-kitty`) attach/detach 테스트를 `verify.sh` T10에 영구 통합.

---

## 3. 자동 통합 검증 결과 (`./verify.sh` — 17 / 17 PASS)

| ID | 검증 항목 | 검증 내용 | 판정 |
| --- | --- | --- | --- |
| **T1** | `tmux.conf` 로드 및 옵션/바인딩 | 오류 0건, `extended-keys`, `allow-passthrough`, `escape-time`, `history-limit`, 전용키 확인 | **PASS** |
| **T2** | `agy-tmux` 멀티 패인 런처 & 재접속 | `dev`(3패인)/`pair`(4패인) 생성, 중복 생성 방지(`EXISTING:`), 배지 확인 | **PASS** |
| **T3** | 실제 `agy` TUI 실행·실연동 배지·리사이즈 | `agy` 프로세스 리사이즈 후 유지, `title` 스크립트 자동 호출 및 `@agy_badge` 기록 | **PASS** |
| **T4** | `capture-pane` → `agy -p` 에러 진단 E2E | Python `KeyError` 유발 후 `status=SUCCESS` 원인·해결책 진단 | **PASS** |
| **T5** | `agy-title-tmux.sh` 상태 전이 | `working`→`승인대기`→`idle`→`error` 4단계 배지·옵션 반영 | **PASS** |
| **T6** | `agy-hook-tmux.sh` 훅 JSON 계약 | `Stop`→`{"decision":"allow"}`, `PostToolUse`→`{}` 및 배지 갱신 | **PASS** |
| **T7** | Git Worktree 병렬 tmux 에이전트 | 독립 worktree/브랜치/창 격리 생성 및 `clean` 완전 정리 | **PASS** |
| **T8** | 패인 로그 저장 & `fzf` 스위처 목록 | 저장 로그 내용 확인 및 전체 세션·배지 목록 출력 | **PASS** |
| **T9** | 백그라운드 `stream-json` 2턴 유지 | `exit=0`, `num_turns=2`, 1턴 토큰 2턴 기억 확인 | **PASS** |
| **T10** | `at` · 한글 메뉴 · 실제 PTY 접속 | 2칸 생성/재접속/목록/종료, `F1`/`F2`/클릭 바인딩, PTY attach→`Ctrl+b d` 정상 | **PASS** |
| **T11** | `at` 퍼미션·임의 `agy` 옵션 전달 | 직접 플래그/`--`/조합/공백·따옴표/`AGY_DEFAULT_OPTS` + 실제 프로세스 인자 확인 | **PASS** |
| **T12** | `F3`/`F4` · 신규키 · 80% 컨텍스트 경고 | `F3`/`F4`/`P`/`!`/`T` 바인딩 + 85.4% `⚠️정리권장` 배지 확인 | **PASS** |
| **T13** | 재부팅 대비 저장/복원 (`at save`/`restore`) | `save` → `kill-server` → `restore` 2칸 구조 및 `agy` 자동 재실행 | **PASS** |
| **T14** | 승인대기 점프 & 터미널→제미나이 직송 | 승인대기 최우선 탐지 + 로그 캡처·직송·포커스 자동 전환 | **PASS** |
| **T15** | 실시간 화면 녹화 & `at go` 순간이동 | `pipe-pane` 녹화/중지(`🔴REC`)·로그 기록 + 실행중/폴더 목록 확인 | **PASS** |
| **T16** | 2줄 반응형 상세 사용량·게이지·토큰·대시보드 | 3단계 폭 반응형, 0ms 소수점 인제스트, 타 패인 세션토큰 유지, `--detail` 확인 | **PASS** |
| **T17** | 크로스 플랫폼 호환성 & 보안 감사 | Bash 3.2/macOS/WSL 금지 구문 0건, 개인 경로 유출 0건, 공용 헬퍼 단위 통과 | **PASS** |
