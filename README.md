# 🤖 agy-tmux — Antigravity CLI (`agy`) 전용 초간단 `tmux` 작업 환경

> **Linux · macOS · Windows (WSL2 / MSYS2) 완벽 지원** · `tmux 3.2 ~ 3.8+` · 외부 `tmux` 플러그인 불필요 (순수 Bash + `jq` + `fzf`)

**단축키를 외우지 않아도 됩니다.**
어느 폴더에서든 터미널에 **`at`** 한 단어만 입력하면, **왼쪽엔 제미나이(`agy`) · 오른쪽엔 일반 터미널**이 나란히 열리고, 화면 맨 아래에서 **실시간 할당량 게이지·리셋 카운트다운·대화 토큰**을 확인하며 **`F1`~`F4` 1타 키와 한글 메뉴**로 모든 기능을 바로 쓸 수 있습니다.

```text
+----------------------------------+----------------------+
| ● P1:agy [✅ 대기 30.2%]   [확대] | ○ P2:bash      [확대] |
|                                  |                      |
|      🤖 왼쪽: 제미나이 (agy)      |   💻 오른쪽: 내 터미널 |
|                                  |                      |
|    여기서 평소처럼 대화/작업      |  프로그램 실행·에러 확인|
|    (마우스 클릭 또는 F3 이동)     |  (에러 나면 F2 누르기!) |
+----------------------------------+----------------------+
| 📁 agy-project  1:작업실           🤖 Gemini 4 Neon (XHigh) │ ✅ 대기 │ 11-29 08:00 |
| 📊 [Pro] 5h ███████░░░ 72.4%(3h06m·02:38) │ 주간 ████████░░ 79.5%(5d16h·12/04) │ 3P 100% │ 💬 15.2K/1.0M(1.4%)   ☰ 메뉴(F1/클릭) F2:에러 F3:이동 F4:확대 |
+------------------------------------------------------------------------------------------------------------------------------------------------------------+
```

---

## 목차
1. [주요 기능 한눈에 보기](#1-주요-기능-한눈에-보기)
2. [OS별 설치 방법 (Linux · macOS · Windows)](#2-os별-설치-방법-linux--macos--windows)
3. [초간단 시작하기 (`at` 명령어)](#3-초간단-시작하기-at-명령어)
4. [`agy` 퍼미션 및 추가 옵션 자유 지정](#4-agy-퍼미션-및-추가-옵션-자유-지정)
5. [한글 통합 메뉴 (`F1` / `Ctrl+b m` / 하단 클릭)](#5-한글-통합-메뉴-f1--ctrlb-m--하단-클릭)
6. [전체 단축키 치트시트](#6-전체-단축키-치트시트)
7. [2줄 반응형 상세 사용량 상태바 & 대시보드](#7-2줄-반응형-상세-사용량-상태바--대시보드)
8. [고급 기능 (`agy-tmux` / `agy-worktree`)](#8-고급-기능-agy-tmux--agy-worktree)
9. [크로스 플랫폼 아키텍처 & 파일 구조](#9-크로스-플랫폼-아키텍처--파일-구조)
10. [자동 검증 (`verify.sh`) & 문제 해결 (FAQ)](#10-자동-검증-verifysh--문제-해결-faq)

---

## 1. 주요 기능 한눈에 보기

- **꺼지지 않는 작업실**: 터미널을 닫거나 SSH 연결이 끊겨도 백그라운드에서 제미나이(`/goal`, `/swarm`, 긴 코드 작업)가 중단 없이 계속 실행되며, 다시 `at`만 입력하면 그대로 복귀합니다.
- **1타 핵심 키 (`F1`~`F4`) + 마우스 클릭**:
  - `F1` *(또는 하단 `☰ 메뉴` 클릭)*: **16개 기능 한글 통합 메뉴**
  - `F2`: **방금 터미널에 뜬 에러를 복사 없이 제미나이에게 즉시 진단**
  - `F3`: **왼쪽 제미나이 ↔ 오른쪽 터미널 1타 칸 이동**
  - `F4` *(또는 칸 우측 상단 `[확대]` 클릭)*: **현재 칸 전체화면 확대 ↔ 원복**
- **2줄 반응형 상세 사용량 표시**: 하단 2번째 줄에 요금제(`[Pro]`), **Gemini 5시간/주간 10칸 게이지 바 + 소수점 잔여% + 동적 리셋 카운트다운 + 3P(Claude/GPT) 한도 + 현재 대화 누적 토큰**을 상시 표시합니다.
- **터미널 → 제미나이 원클릭 직송 (`Ctrl+b P`)**: 오른쪽 터미널 최근 200줄을 저장해 왼쪽 제미나이 입력창에 `@로그경로 `로 바로 첨부하고 포커스를 이동합니다.
- **PC 재부팅 대비 저장/복원 (`at save` / `at restore`)**: 외부 플러그인 없이 현재 켜둔 모든 방·분할·경로를 저장하고, 재부팅 후 `agy --continue`(최근 대화 이어하기)로 자동 복원합니다.
- **프로젝트 순간이동 (`at go`)**: 프로젝트 폴더와 실행 중인 방을 `fzf`로 검색해 1초 만에 이동합니다.
- **백그라운드 알림 & 즉시 점프 (`Ctrl+b !`)**: 다른 창 작업 중 제미나이가 승인 대기(`🔔`)·완료(`✅`)·오류(`❌`)가 되면 OS 데스크톱 알림(Linux `notify-send` / macOS 알림센터 / Windows 알림)을 보내고 `Ctrl+b !`로 즉시 점프합니다.
- **Git Worktree 병렬 에이전트 (`agy-worktree`)**: 동일 저장소에서 기능/버그별 독립 브랜치·Worktree·전용 창을 열어 파일 충돌 없이 병렬 작업합니다.

---

## 2. OS별 설치 방법 (Linux · macOS · Windows)

사전 준비: [Antigravity CLI (`agy`)](https://antigravity.google/docs/getting-started)가 설치 및 로그인되어 있어야 합니다.

### 🐧 Linux (Arch · Ubuntu/Debian · Fedora)

#### 1) 필수 도구 설치
```bash
# Arch Linux / CachyOS / Manjaro
sudo pacman -S --needed tmux jq fzf python git wl-clipboard libnotify

# Ubuntu / Debian
sudo apt update && sudo apt install -y tmux jq fzf python3 git xclip libnotify-bin

# Fedora
sudo dnf install -y tmux jq fzf python3 git wl-clipboard xclip libnotify
```

#### 2) 클론 및 원클릭 설치
```bash
git clone https://github.com/kimjiho680629/agy-tmux.git ~/.local/share/agy-tmux
~/.local/share/agy-tmux/install.sh --with-agy-config
```

---

### 🍎 macOS (Apple Silicon / Intel · Homebrew)

#### 1) 필수 도구 설치
```bash
brew install tmux jq fzf python3 git
```
> **추천 터미널**: iTerm2, Ghostty, kitty, WezTerm, Alacritty (기본 Terminal.app에서도 동작하지만 TrueColor·확장키 활용을 위해 위 터미널 권장)

#### 2) 클론 및 원클릭 설치
```bash
git clone https://github.com/kimjiho680629/agy-tmux.git ~/.local/share/agy-tmux
~/.local/share/agy-tmux/install.sh --with-agy-config
```

#### 3) macOS PATH 추가 (`~/.zshrc`)
macOS 기본 `PATH`에 `~/.local/bin`이 없다면 아래 한 줄을 `~/.zshrc`에 추가하고 `source ~/.zshrc`를 실행하세요.
```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

> **macOS `F1`~`F4` 팁**: macOS 키보드 기본 설정에서 `F1`~`F4`가 화면 밝기/미션 컨트롤로 동작한다면, `fn + F1~F4`를 누르거나 **시스템 설정 → 키보드 → 키보드 단축키 → 기능 키 → F1, F2 등의 키를 표준 기능 키로 사용**을 켜면 1타로 바로 쓸 수 있습니다. 물론 언제든 **`Ctrl+b m`** 또는 **하단 `[☰ 메뉴]` 마우스 클릭**으로도 동일하게 열 수 있습니다.

---

### 🪟 Windows (WSL2 권장 · MSYS2 지원)

Windows 기본 PowerShell/CMD는 POSIX `pty` 기반의 `tmux`를 네이티브로 실행할 수 없으므로 **WSL2(권장)** 또는 **MSYS2** 환경에서 실행합니다.

#### 방법 1: Windows + WSL2 (강력 권장 · Windows Terminal 완벽 연동)
1. **WSL2 설치** *(이미 설치되어 있다면 생략)* — 관리자 권한 PowerShell에서 실행 후 재부팅:
   ```powershell
   wsl --install
   ```
2. **PowerShell 원클릭 설치 도우미 실행**:
   ```powershell
   git clone https://github.com/kimjiho680629/agy-tmux.git
   powershell -ExecutionPolicy Bypass -File .\agy-tmux\windows\install-wsl.ps1
   ```
   *(또는 WSL2 터미널 안에서 Linux Ubuntu 설치 명령과 동일하게 `git clone` 후 `./install.sh --with-agy-config` 실행)*
3. **Windows CMD / PowerShell에서 바로 `at` 실행하기 (선택)**:
   - 저장소 안의 [`windows/at.cmd`](windows/at.cmd)가 있는 폴더를 Windows 사용자 환경변수 `PATH`에 추가하면, Windows PowerShell/CMD에서도 `at`을 쳐서 즉시 WSL2 `agy-tmux`로 진입할 수 있습니다.
   - 클립보드 복사(`clip.exe` + UTF-16LE 한글 보존)와 Windows 알림이 자동으로 연동됩니다.

#### 방법 2: MSYS2 (WSL2 없이 가볍게 쓰기)
1. [MSYS2](https://www.msys2.org/) 설치 후 MSYS2 터미널에서 실행:
   ```bash
   pacman -S --needed tmux jq fzf python git
   git clone https://github.com/kimjiho680629/agy-tmux.git ~/.local/share/agy-tmux
   ~/.local/share/agy-tmux/install.sh --with-agy-config
   echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
   source ~/.bashrc
   ```

---

### 설치 옵션 & 제거(원상 복구)
- **`./install.sh`**: `~/.local/share/agy-tmux`, `~/.config/tmux/tmux.conf`, `~/.local/bin/{at,agy-tmux,agy-worktree,agy-pane-ask}` 연결만 설치.
- **`./install.sh --with-agy-config`** *(권장)*: 위 항목 + 기존 `~/.gemini/antigravity-cli/settings.json` 및 `~/.gemini/config/hooks.json`을 **자동 백업(`.bak_날짜`)**한 뒤 tmux 최적화 설정(`altScreenMode: "never"`, `clearScrollbackOnResize: false`, `notifications: true`, `title` 스크립트, `Stop`/`PostToolUse` 훅)을 안전 병합.
- **설치 제거 (롤백)**:
  ```bash
  ~/.local/share/agy-tmux/install.sh --uninstall
  ```

---

## 3. 초간단 시작하기 (`at` 명령어)

어느 폴더에서든 터미널에 **`at`**만 입력하면 바로 실행됩니다.

| 명령어 | 설명 |
| --- | --- |
| `at` | 현재 폴더에서 **[왼쪽 제미나이 \| 오른쪽 터미널]** 2칸 작업실 열기 *(이미 켜둔 방이면 그대로 복귀)* |
| `at <폴더>` | 지정한 폴더에서 작업실 열기 |
| `at y` | 권한을 묻지 않고 자동 승인 모드로 실행 (`--dangerously-skip-permissions`) |
| `at 2` | **제미나이 2개 나란히** + 아래 터미널 1개 모드로 열기 |
| `at 1` | 제미나이 1개 전체화면 집중 모드로 열기 |
| `at go` *(또는 `at p`)* | 프로젝트 폴더 + 실행 중인 방 목록에서 `fzf`로 검색해 **1초 순간이동** |
| `at save` / `at restore` | **PC 재부팅 대비** 모든 작업실 구조 저장 / 재부팅 후 `agy --continue` 자동 복원 |
| `at usage` | 제미나이·Claude/GPT 할당량 게이지·리셋 시각·대화 토큰 상세 대시보드 조회 |
| `at menu` | 터미널 밖에서도 화살표로 고르는 한글 시작 메뉴 열기 |
| `at list` | 현재 백그라운드에서 돌아가는 모든 작업실 목록 보기 |
| `at stop [방이름]` | 작업실 완전히 끄기 *(이름 생략 시 현재 폴더 방 종료)* |
| `at stop all` | 켜져 있는 모든 작업실 한꺼번에 끄기 |
| `at help` | 전체 단축키·퍼미션 옵션·사용법 스크롤/검색 도움말 보기 |

---

## 4. `agy` 퍼미션 및 추가 옵션 자유 지정

`at` 뒤에 `agy` 옵션을 **그대로 붙이거나**, 공백·프롬프트가 포함된 옵션은 **`--` 뒤에** 입력하면 그대로 전달됩니다.

### 4-1. 퍼미션 / 안전 옵션
```bash
at --dangerously-skip-permissions        # 모든 도구·명령·수정 자동 승인 ('at y' 동일)
at --mode auto                           # 안전한 작업은 자동 승인, 위험 명령만 확인
at --mode accept-edits                   # 파일 수정만 자동 승인, 터미널 명령은 확인
at --mode plan                           # 바로 수정하지 않고 먼저 분석·계획 수립
at --sandbox                             # OS 샌드박스(격리 환경) 안에서 명령 실행
at --mode auto --sandbox                 # 자동 모드 + 샌드박스 동시 적용
```

### 4-2. 대화 · 모델 · 작업 범위 · 첫 질문 조합
```bash
at -c                                    # 최근 대화 이어하기 (--continue)
at -r <대화ID>                           # 특정 대화 ID 이어하기 (--resume)
at --model gemini-4-neon-high            # 모델 고정 (목록 확인: agy models)
at --effort high                         # 추론 깊이 지정 (low/medium/high/xhigh/max)
at --add-dir /다른/폴더                  # 다른 폴더도 작업 범위에 함께 추가
at --remote-control                      # 웹/모바일 원격 제어 켜고 시작
at y -c --model gemini-4-neon-xhigh      # 자동승인 + 대화 이어하기 + 모델 지정
at 2 --mode accept-edits --sandbox       # 제미나이 2개 모두 수정자동 + 샌드박스
at -- -i "이 프로젝트 구조 설명해줘"     # 시작하자마자 첫 질문 던지고 대화 유지
```

### 4-3. 기본 옵션 영구 고정 (`AGY_DEFAULT_OPTS`)
매번 치기 귀찮은 옵션은 `~/.bashrc` 또는 `~/.zshrc`에 추가해 두세요.
```bash
export AGY_DEFAULT_OPTS="--mode auto --sandbox"
export AGY_PROJECTS_DIR="$HOME/Projects"   # at go 기본 프로젝트 탐색 경로 지정
```

> **참고**: 이미 열려 있는 방에 재접속하면 기존 실행 상태가 유지됩니다. 새 옵션을 적용하려면 `at stop` 후 다시 켜거나, 제미나이 안에서 **`Shift+Tab`** 또는 **`/permissions`**로 즉시 변경하세요.

---

## 5. 한글 통합 메뉴 (`F1` / `Ctrl+b m` / 하단 클릭)

작업실 안에서 **`F1`**, **`Ctrl+b` 후 `m`**, 또는 **하단 오른쪽 파란색 `☰ 메뉴(F1/클릭)` 마우스 클릭**으로 16개 기능 메뉴를 바로 열 수 있습니다.

| 번호 | 메뉴 항목 | 동작 |
| --- | --- | --- |
| **1** | `🔍 에러 해결` | 방금 터미널에 뜬 에러를 제미나이에게 즉시 분석 (`F2`) |
| **2** | `📤 제미나이 직송` | 이 터미널 출력을 왼쪽 제미나이 입력창에 바로 첨부 + 포커스 이동 (`Ctrl+b P`) |
| **3** | `💬 화면 질문` | 지금 터미널 화면을 보여주며 직접 질문 입력 |
| **4** | `🔔 승인대기 점프` | 승인 대기·오류 중인 제미나이로 즉시 자동 점프 (`Ctrl+b !`) |
| **5** | `🤖 제미나이 추가` | 오른쪽(45%)에 일반 `agy` 창 하나 더 열기 |
| **6** | `⚡ 자동승인 제미나이` | `--dangerously-skip-permissions` 창 하나 더 열기 |
| **7** | `🛡️ 안전자동 제미나이` | `--mode auto --sandbox` 창 하나 더 열기 |
| **8** | `⚙️ 옵션 지정 제미나이` | 원하는 `agy` 옵션을 직접 입력해 창 열기 |
| **9** | `💻 터미널 추가` | 아래쪽에 일반 터미널 창 하나 더 열기 |
| **10** | `🔀 창 목록 이동` | 켜둔 모든 방/창 상태와 30줄 라이브 화면을 미리보며 이동 |
| **11** | `📊 사용량 상세` | 5시간/주간 잔여량 게이지·카운트다운·토큰·크레딧 상세 대시보드 (`Ctrl+b U`) |
| **12** | `💾 작업실 저장` | 재부팅 대비 현재 모든 작업실 스냅샷 저장 (`at restore`로 복원) |
| **13** | `🔴 화면 녹화 토글` | 현재 칸 출력을 `~/agy-logs/*.log`로 실시간 녹화 켜기/끄기 (`Ctrl+b T`) |
| **14** | `📋 화면 복사` | 현재 화면 로그 저장 + `@파일경로` 클립보드 복사 (`Ctrl+V`로 첨부) |
| **15** | `🚪 잠깐 나가기` | 작업은 백그라운드에 유지하고 창만 닫기 |
| **16** | `📖 도움말` | 전체 단축키·퍼미션 옵션·사용법 스크롤/검색 뷰어 열기 |

---

## 6. 전체 단축키 치트시트

> **단축키 입력 요령**: `Ctrl+b` 후 `X`는 **`Ctrl`과 `b`를 같이 눌렀다 둘 다 손을 뗀 뒤** 이어서 `X`를 누릅니다.
> `Ctrl+a`(`agy` 줄 맨 앞) 및 `Alt+J/S/X/M`(`agy` 서브에이전트/Swarm)과 충돌하지 않도록 설계되었습니다.

### 6-1. 마우스 & 1타 조작 (`F1`~`F4` 핵심 라인)
| 조작 | 기능 |
| --- | --- |
| `F1` / 하단 `☰ 메뉴` 클릭 | 한글 통합 메뉴 열기 |
| `F2` | 현재 칸 최근 에러 자동 분석 팝업 |
| `F3` | **왼쪽 제미나이 ↔ 오른쪽 터미널 1타 칸 이동** |
| `F4` / 칸 우측 상단 `[확대]` 클릭 | **현재 칸 전체화면 확대 ↔ 원복 1타 토글** |
| 마우스 클릭 / 휠 | 칸 이동 / 위아래 스크롤 |
| 마우스 드래그 | 선택 영역 자동 OS 클립보드 복사 (`pbcopy` / `clip.exe` / `wl-copy` / `xclip`) |
| 칸 경계선 드래그 | 좌우/상하 칸 크기 조절 |

### 6-2. 제미나이(`agy`) 전용 단축키
| 단축키 | 기능 |
| --- | --- |
| `Ctrl+b` → `m` | 한글 통합 메뉴 열기 |
| `Ctrl+b` → `E` | 현재 칸 최근 120줄 에러 자동 분석 팝업 (`F2` 동일) |
| `Ctrl+b` → `P` | 현재 터미널 출력(200줄)을 왼쪽 제미나이 입력창에 바로 첨부 + 포커스 이동 |
| `Ctrl+b` → `!` | 승인대기(`🔔`) 또는 오류(`❌`) 제미나이로 즉시 자동 점프 |
| `Ctrl+b` → `U` | 제미나이 상세 사용량 대시보드 조회 & 즉시 새로고침 팝업 |
| `Ctrl+b` → `T` | 현재 칸 출력 실시간 파일 녹화 ON/OFF (`~/agy-logs/*.log`, `🔴REC` 표시) |
| `Ctrl+b` → `Q` | 현재 칸 화면 기반 사용자 질문 입력 팝업 |
| `Ctrl+b` → `A` / `g` | 오른쪽 45% 분할 `agy` / 85% 플로팅 팝업 `agy` |
| `Ctrl+b` → `S` | 현재 칸 로그 500줄 저장 + `@파일경로` 클립보드 복사 |
| `Ctrl+b` → `W` | `fzf` 전체 방/창 실시간 상태 스위처 & 30줄 미리보기 점프 |

### 6-3. `tmux` 창(탭) · 칸(패인) · 스크롤 관리
| 단축키 | 기능 |
| --- | --- |
| `Ctrl+b` → `d` | 잠깐 나가기 *(작업은 뒤에서 계속 유지)* |
| `Ctrl+b` → `z` | 현재 칸 전체화면 확대 / 원복 (`F4` 동일) |
| `Ctrl+b` → `o` | 다음 칸으로 번갈아 이동 *(좌우 2칸일 때 편리)* |
| `Ctrl+b` → `← ↓ ↑ →` 또는 `h j k l` | 방향 칸 이동 (`H/J/K/L`: 칸 크기 조절) |
| `Ctrl+b` → `q` → 숫자(`1`,`2`) | 화면에 뜨는 번호 눌러 바로 이동 |
| `Ctrl+b` → `\|` / `-` | 좌우 / 상하 칸 나누기 *(현재 폴더 유지)* |
| `Ctrl+b` → `x` | 현재 칸 닫기 (`y` 확인) |
| `Ctrl+b` → `c` / `n` / `p` / `1~9` / `w` | 새 탭 / 다음 / 이전 / 번호 이동 / 탭 목록 |
| `Ctrl+b` → `,` | 현재 탭 이름 변경 |
| `Ctrl+b` → `[` | 스크롤/검색 모드 (`/`·`?` 검색, `v` 선택, `y` 복사, `q` 종료) |
| `Ctrl+b` → `r` | `tmux.conf` 설정 즉시 리로드 |

### 6-4. 제미나이(`agy`) 내부 필수 키 & 슬래시 명령
| 키 / 명령 | 기능 |
| --- | --- |
| `Shift+Enter` / `Ctrl+J` | 전송하지 않고 줄바꿈 |
| `Shift+Tab` | 실행 모드 즉시 전환 (`default` / `accept-edits` / `auto` / `plan`) |
| `Esc` / `Ctrl+C` | 실행 중인 제미나이 작업 즉시 중단 |
| `Ctrl+V` / `Ctrl+G` | 클립보드(텍스트·로그·이미지) 붙여넣기 / 외부 에디터(`nvim`/`vim`) 편집 |
| `Alt+J` / `Ctrl+K` | 승인 대기 서브에이전트로 점프 / 빠른 승인 |
| `/permissions`, `/config` | 퍼미션 규칙·설정 대화형 편집 |
| `/diff`, `/compact`, `/rewind`, `/resume` | 변경점 보기 / 대화 요약 / 되돌리기 / 이전 대화 복귀 |
| `/goal <목표>`, `/swarm <작업>` | 장시간 자율 실행 / 멀티 에이전트 협업 |
| `/exit` *(또는 `Ctrl+D` 2회)* | 제미나이 종료 |

---

## 7. 2줄 반응형 상세 사용량 상태바 & 대시보드

- **하단 1번째 줄**: 방 이름(`📁`), 탭 목록, **현재 방 활성 모델(`🤖 Gemini 4 Neon (XHigh)`)**, 실시간 상태 배지, 날짜·시각
- **하단 2번째 줄**:
  - **왼쪽**: `📊 [Pro] 5h ███████░░░ 72.4%(3h06m·02:38) │ 주간 ████████░░ 79.5%(5d16h·12/04) │ 3P 100% │ 💬 15.2K/1.0M(1.4%)`
  - **오른쪽**: `☰ 메뉴(F1/클릭)  F2:에러 F3:이동 F4:확대  나가기:Ctrl+b d`
- **설계 특징**:
  - **하이브리드 0ms 실시간 갱신**: 대화 중에는 `agy` 내부 페이로드(`.quota`, `.context_window`, `.model`, `.plan_tier`)에서 **추가 API 호출 없이 0ms로 소수점 1자리까지 즉시 갱신**하며, 대기/미실행 시에는 `agy -p /usage` 비동기 캐시(120초 TTL + POSIX 원자 락)로 자동 폴백합니다.
  - **동적 카운트다운**: UTC 리셋 시각을 기준으로 남은 시간(`3h06m`, `5d16h`)을 매 렌더링마다 로컬에서 계산합니다.
  - **3단계 자동 색상 경고**: 잔여량 **50%↑ 초록** / **20~49% 노랑** / **20%↓ 빨강 굵게**. 대화 컨텍스트 80%↑ 시 **`⚠️정리권장`** 자동 표시.
  - **3단계 폭 자동 반응형**: `>=170컬럼` 풀 상세(10칸 게이지) / `125~169` 중간(5칸 게이지) / `<125` 컴팩트.
  - **세션 단위 상시 유지**: 오른쪽 터미널 칸으로 이동해도 같은 방의 활성 모델과 대화 토큰(`💬`)이 유지됩니다.

---

## 8. 고급 기능 (`agy-tmux` / `agy-worktree`)

- **세부 레이아웃 런처 (`agy-tmux`)**: 방 이름·레이아웃(`dev`/`pair`/`single`)·모델·옵션을 직접 지정합니다.
  ```bash
  agy-tmux -n my-api -l pair -y -c -m gemini-4-neon-xhigh ~/Projects/my-api -- --sandbox
  ```
- **Git 브랜치별 병렬 에이전트 (`agy-worktree`)**: 같은 Git 저장소에서 여러 기능/버그를 파일 충돌·컨텍스트 오염 없이 병렬 작업합니다.
  ```bash
  agy-worktree create feat-auth       # 독립 worktree + 새 브랜치 + 전용 tmux 창 생성
  agy-worktree create fix-bug --yolo  # 자동승인 모드로 병렬 창 생성
  agy-worktree list                   # 생성된 worktree 목록 확인
  agy-worktree clean feat-auth        # tmux 창 + worktree + 브랜치 일괄 정리
  ```

---

## 9. 크로스 플랫폼 아키텍처 & 파일 구조

| 기능 영역 | Linux (Wayland / X11) | macOS (Homebrew) | Windows (WSL2 / MSYS2) |
| --- | --- | --- | --- |
| **클립보드** (`agy-clip-copy.sh`) | `wl-copy` → `xclip`/`xsel` → OSC 52 | `pbcopy` → OSC 52 | `iconv UTF-16LE \| clip.exe` → `powershell.exe` |
| **데스크톱 알림** (`agy-notify.sh`) | `notify-send` | `osascript` 알림센터 | `wsl-notify-send.exe` → PowerShell BalloonTip |
| **UTC→로컬 시간 변환** (`_agy-platform.sh`) | `python3` → GNU `date -d` | `python3` → BSD `date -j/-r` | `python3` → GNU `date -d` |
| **비차단 락 / 타임아웃** | POSIX `mkdir` 원자 락 / `timeout` | POSIX `mkdir` 원자 락 / `gtimeout`·`python3` | POSIX `mkdir` 원자 락 / `timeout` |
| **Bash 호환성** | Bash 4/5+ | **macOS 기본 Bash 3.2 완벽 호환** (`mapfile` 미사용) | Bash 4/5+ |
| **실시간 로그 필터** (`agy-log-toggle.sh`) | `python3 -u` → `perl` → `cat` | `python3 -u` → `perl` → `cat` | `python3 -u` → `perl` → `cat` |
| **`tmux` 버전 호환** (`tmux.conf`) | `tmux 3.2 ~ 3.8+` (`%if` 조건 분기) | `tmux 3.2 ~ 3.8+` | `tmux 3.2 ~ 3.8+` |

### 디렉토리 구조
```text
agy-tmux/
├── bin/
│   ├── at                          # 초간단 메인 실행기 (전역 명령)
│   └── agy-tmux                    # 고급 멀티 레이아웃 런처
├── scripts/
│   ├── _agy-platform.sh            # OS 감지·경로해석·시간변환·POSIX락·타임아웃 공용 헬퍼
│   ├── agy-clip-copy.sh            # Linux/macOS/Windows 통합 클립보드 복사
│   ├── agy-notify.sh               # Linux/macOS/Windows 통합 데스크톱 알림
│   ├── agy-menu.sh                 # 16개 항목 한글 통합 팝업 메뉴
│   ├── agy-usage-status.sh         # 하이브리드 실시간 사용량·게이지·카운트다운·상세 대시보드
│   ├── agy-title-tmux.sh           # agy title 커스텀 스크립트 (배지·토큰·0ms 쿼터 인제스트)
│   ├── agy-hook-tmux.sh            # agy hooks.json (Stop/PostToolUse) 연동
│   ├── agy-pane-ask.sh             # capture-pane -> agy -p 에러 자동 분석/질의 팝업
│   ├── agy-send-to-agy.sh          # 오른쪽 터미널 출력 -> 왼쪽 agy 입력창 원클릭 직송
│   ├── agy-jump-waiting.sh         # 승인대기(🔔)/오류(❌) 제미나이 자동 점프
│   ├── agy-session-state.sh        # PC 재부팅 대비 작업실 스냅샷 저장/복원
│   ├── agy-log-toggle.sh           # pipe-pane 실시간 파일 녹화 토글 (🔴REC)
│   ├── agy-save-pane.sh            # 패인 로그 저장 + '@파일경로' 클립보드 복사
│   ├── agy-switcher.sh             # fzf 전체 방/칸 라이브 미리보기 스위처
│   └── agy-worktree-spawn.sh       # Git Worktree + tmux 병렬 에이전트
├── config/
│   ├── agy-settings-recommended.json
│   └── agy-hooks-recommended.json
├── windows/
│   ├── install-wsl.ps1             # Windows PowerShell WSL2 원클릭 설치 도우미
│   └── at.cmd                      # Windows CMD/PowerShell -> WSL2 at 실행 래퍼
├── tmux.conf                       # 크로스 플랫폼 tmux 3.2~3.8+ 최적화 설정
├── install.sh                      # 자동 백업 포함 크로스 플랫폼 안전 설치/제거
├── verify.sh                       # 격리 소켓 기반 17개 항목 E2E + 호환성·보안 자동 검증
├── EASY_GUIDE.md                   # 1분 초보자 빠른 안내서
├── REPORT.md                       # 상세 기술 설계 및 검증 기록
└── LICENSE                         # MIT
```

---

## 10. 자동 검증 (`verify.sh`) & 문제 해결 (FAQ)

### 자동 통합 검증 실행
격리된 임시 `tmux` 소켓(`tmux -L agy-verify-...`)을 사용하므로 현재 사용 중인 `tmux` 방에 영향을 주지 않고 **17개 전체 시나리오**를 안전하게 검증합니다.
```bash
~/.local/share/agy-tmux/verify.sh
```
- **T1~T16**: `tmux.conf` 로드, `agy-tmux` 멀티 패인, 실제 `agy` TUI 실행·리사이즈, 에러 자동 진단 E2E, `title` 4단계 상태 전이, `hooks.json` JSON 계약, Git Worktree 병렬 격리·정리, 로그 저장 & `fzf` 스위처, 백그라운드 `stream-json` 2턴 유지, `at` 및 실제 PTY(`xterm-kitty`) 접속·분리, 퍼미션·임의 옵션 전달, `F3`/`F4` & 80% 컨텍스트 경고, 재부팅 대비 저장/복원, 승인대기 점프 & 로그 직송, 실시간 녹화 & `at go`, 2줄 반응형 상세 사용량·게이지·토큰·대시보드
- **T17**: 크로스 플랫폼(Bash 3.2/macOS/WSL) 금지 구문 0건, 개인 경로 유출 0건, 공용 플랫폼 헬퍼 단위 검증

### 자주 묻는 질문 (FAQ)
- **Q. 기존 `~/.tmux.conf`가 있어서 새 설정이 안 읽힙니다.**
  - `tmux`는 `~/.tmux.conf`를 `~/.config/tmux/tmux.conf`보다 우선 읽습니다. 기존 `~/.tmux.conf`를 백업 후 삭제하거나, 파일 맨 끝에 `source-file ~/.config/tmux/tmux.conf`를 추가하세요.
- **Q. `at go`에서 내가 자주 쓰는 프로젝트 폴더가 나오게 하려면?**
  - `~/.bashrc` 또는 `~/.zshrc`에 `export AGY_PROJECTS_DIR="/내/프로젝트/상위폴더"`를 추가하세요.
- **Q. 경로는 다른데 폴더 이름이 똑같은 두 프로젝트에서 `at`을 쓰면 겹치지 않나요?**
  - `at`은 폴더 이름으로 방 이름(`agy-폴더명`)을 생성합니다. 이름이 겹치는 경우에만 `agy-tmux -n 원하는방이름 /경로`로 고유 방 이름을 지정하세요.
- **Q. macOS에서 `Ctrl+b`나 `Shift+Enter`가 잘 안 먹힙니다.**
  - iTerm2에서는 **Settings → Profiles → Keys → Left Option Key: Esc+** 및 **Report modifiers using CSI u**를 켜고, Ghostty/kitty/WezTerm은 별도 설정 없이 바로 동작합니다.
