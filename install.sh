#!/usr/bin/env bash
# ==============================================================================
# install.sh : Linux · macOS · Windows(WSL2/MSYS2) 공용 안전 설치/제거 스크립트
# 사용법:
#   ./install.sh                    # tmux.conf + ~/.local/share/agy-tmux + ~/.local/bin 링크
#   ./install.sh --with-agy-config  # agy settings.json 및 hooks.json 안전 백업 후 병합 포함
#   ./install.sh --uninstall        # 설치한 심볼릭 링크 제거
# ==============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/_agy-platform.sh
source "${REPO_DIR}/scripts/_agy-platform.sh"

OS_TYPE="$(agy_detect_os)"
SHARE_LINK="$HOME/.local/share/agy-tmux"
WITH_AGY=0
UNINSTALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-agy-config) WITH_AGY=1; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help)
      echo "사용법: $0 [--with-agy-config] [--uninstall]"
      exit 0
      ;;
    *) echo "알 수 없는 옵션: $1" >&2; exit 1 ;;
  esac
done

STAMP="$(date +%Y%m%d_%H%M%S)"

if [[ "$UNINSTALL" -eq 1 ]]; then
  for target in \
    "$HOME/.config/tmux/tmux.conf" \
    "$HOME/.local/bin/at" \
    "$HOME/.local/bin/agy-tmux" \
    "$HOME/.local/bin/agy-worktree" \
    "$HOME/.local/bin/agy-pane-ask" \
    "$SHARE_LINK"; do
    if [[ -L "$target" ]]; then
      rm -f "$target"
      echo "링크 제거: $target"
    fi
  done
  echo "제거 완료. (~/.gemini 설정을 되돌리려면 *.bak_* 백업 파일을 복원하세요.)"
  exit 0
fi

# 0. 필수 의존성 사전 점검 및 OS별 설치 명령 안내
MISSING_REQ=()
for cmd in tmux jq; do
  command -v "$cmd" >/dev/null 2>&1 || MISSING_REQ+=("$cmd")
done
MISSING_OPT=()
for cmd in fzf python3 git; do
  command -v "$cmd" >/dev/null 2>&1 || MISSING_OPT+=("$cmd")
done

if [[ "${#MISSING_REQ[@]}" -gt 0 ]]; then
  echo "[오류] 필수 도구가 설치되어 있지 않습니다: ${MISSING_REQ[*]}" >&2
  case "$OS_TYPE" in
    macos) echo "  설치 명령 (macOS Homebrew): brew install tmux jq fzf python3" >&2 ;;
    wsl|linux)
      if command -v pacman >/dev/null 2>&1; then
        echo "  설치 명령 (Arch): sudo pacman -S tmux jq fzf python" >&2
      elif command -v apt-get >/dev/null 2>&1; then
        echo "  설치 명령 (Ubuntu/Debian/WSL): sudo apt update && sudo apt install -y tmux jq fzf python3" >&2
      elif command -v dnf >/dev/null 2>&1; then
        echo "  설치 명령 (Fedora): sudo dnf install -y tmux jq fzf python3" >&2
      fi
      ;;
    msys) echo "  설치 명령 (MSYS2): pacman -S tmux jq fzf python" >&2 ;;
  esac
  exit 1
fi

if [[ "${#MISSING_OPT[@]}" -gt 0 ]]; then
  echo "[참고] 권장 도구가 빠져 있어 일부 기능(한글 메뉴/시간 변환/worktree)이 제한될 수 있습니다: ${MISSING_OPT[*]}"
fi

# 1. 실행 권한 부여
chmod +x \
  "${REPO_DIR}/bin/at" \
  "${REPO_DIR}/bin/agy-tmux" \
  "${REPO_DIR}/scripts/_agy-platform.sh" \
  "${REPO_DIR}/scripts/agy-clip-copy.sh" \
  "${REPO_DIR}/scripts/agy-notify.sh" \
  "${REPO_DIR}/scripts/agy-menu.sh" \
  "${REPO_DIR}/scripts/agy-pane-ask.sh" \
  "${REPO_DIR}/scripts/agy-title-tmux.sh" \
  "${REPO_DIR}/scripts/agy-hook-tmux.sh" \
  "${REPO_DIR}/scripts/agy-worktree-spawn.sh" \
  "${REPO_DIR}/scripts/agy-switcher.sh" \
  "${REPO_DIR}/scripts/agy-save-pane.sh" \
  "${REPO_DIR}/scripts/agy-session-state.sh" \
  "${REPO_DIR}/scripts/agy-jump-waiting.sh" \
  "${REPO_DIR}/scripts/agy-send-to-agy.sh" \
  "${REPO_DIR}/scripts/agy-log-toggle.sh" \
  "${REPO_DIR}/scripts/agy-usage-status.sh" \
  "${REPO_DIR}/verify.sh" \
  "${REPO_DIR}/install.sh"

# 2. 표준 홈 경로(~/.local/share/agy-tmux) 연결 (저장소를 어디에 클론했든 일관 동작)
mkdir -p "$HOME/.local/share" "$HOME/.config/tmux" "$HOME/.local/bin"
if [[ "$(agy_resolve_path "$REPO_DIR")" != "$(agy_resolve_path "$SHARE_LINK" 2>/dev/null || echo "")" ]]; then
  if [[ -e "$SHARE_LINK" && ! -L "$SHARE_LINK" ]]; then
    mv "$SHARE_LINK" "${SHARE_LINK}.bak_${STAMP}"
    echo "기존 디렉토리 백업: ${SHARE_LINK}.bak_${STAMP}"
  fi
  ln -sfn "$REPO_DIR" "$SHARE_LINK"
  echo "표준 경로 연결: $SHARE_LINK -> $REPO_DIR"
fi

# 3. ~/.config/tmux/tmux.conf 링크
TMUX_DST="$HOME/.config/tmux/tmux.conf"
if [[ -e "$TMUX_DST" && ! -L "$TMUX_DST" ]]; then
  cp "$TMUX_DST" "${TMUX_DST}.bak_${STAMP}"
  echo "기존 tmux.conf 백업: ${TMUX_DST}.bak_${STAMP}"
fi
ln -sfn "${SHARE_LINK}/tmux.conf" "$TMUX_DST"
echo "연결 완료: $TMUX_DST -> ${SHARE_LINK}/tmux.conf"

if [[ -e "$HOME/.tmux.conf" || -L "$HOME/.tmux.conf" ]]; then
  if [[ "$(agy_resolve_path "$HOME/.tmux.conf" 2>/dev/null || echo "")" != "$(agy_resolve_path "$TMUX_DST" 2>/dev/null || echo "")" ]]; then
    echo "주의: $HOME/.tmux.conf 가 존재합니다. tmux는 ~/.tmux.conf를 우선 읽으므로 충돌 시 정리하거나 ~/.config/tmux/tmux.conf를 source하세요."
  fi
fi

# 4. ~/.local/bin 명령 링크
ln -sfn "${SHARE_LINK}/bin/at" "$HOME/.local/bin/at"
ln -sfn "${SHARE_LINK}/bin/agy-tmux" "$HOME/.local/bin/agy-tmux"
ln -sfn "${SHARE_LINK}/scripts/agy-worktree-spawn.sh" "$HOME/.local/bin/agy-worktree"
ln -sfn "${SHARE_LINK}/scripts/agy-pane-ask.sh" "$HOME/.local/bin/agy-pane-ask"
echo "명령 등록 완료: at, agy-tmux, agy-worktree, agy-pane-ask (~/.local/bin)"

# 5. 선택적 agy settings.json / hooks.json 안전 병합 ($HOME 절대 경로로 확장 적용)
if [[ "$WITH_AGY" -eq 1 ]]; then
  AGY_SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"
  AGY_SNIPPET="${REPO_DIR}/config/agy-settings-recommended.json"
  mkdir -p "$(dirname "$AGY_SETTINGS")"

  TMP_SNIP="$(mktemp)"
  sed "s|~/.local/share/agy-tmux|${SHARE_LINK}|g" "$AGY_SNIPPET" > "$TMP_SNIP"

  if [[ -f "$AGY_SETTINGS" ]]; then
    cp "$AGY_SETTINGS" "${AGY_SETTINGS}.bak_${STAMP}"
    echo "백업 완료: ${AGY_SETTINGS}.bak_${STAMP}"
    TMP_FILE="$(mktemp)"
    jq -s '.[0] * .[1]' "$AGY_SETTINGS" "$TMP_SNIP" > "$TMP_FILE"
    mv "$TMP_FILE" "$AGY_SETTINGS"
    chmod 600 "$AGY_SETTINGS"
  else
    cp "$TMP_SNIP" "$AGY_SETTINGS"
    chmod 600 "$AGY_SETTINGS"
  fi
  rm -f "$TMP_SNIP"
  echo "agy settings.json 병합 완료: $AGY_SETTINGS"

  AGY_HOOKS="$HOME/.gemini/config/hooks.json"
  HOOK_SNIPPET="${REPO_DIR}/config/agy-hooks-recommended.json"
  mkdir -p "$(dirname "$AGY_HOOKS")"

  TMP_HSNIP="$(mktemp)"
  sed "s|~/.local/share/agy-tmux|${SHARE_LINK}|g" "$HOOK_SNIPPET" > "$TMP_HSNIP"

  if [[ -f "$AGY_HOOKS" ]]; then
    cp "$AGY_HOOKS" "${AGY_HOOKS}.bak_${STAMP}"
    echo "백업 완료: ${AGY_HOOKS}.bak_${STAMP}"
    TMP_FILE="$(mktemp)"
    jq -s '.[0] * .[1]' "$AGY_HOOKS" "$TMP_HSNIP" > "$TMP_FILE"
    mv "$TMP_FILE" "$AGY_HOOKS"
  else
    cp "$TMP_HSNIP" "$AGY_HOOKS"
  fi
  rm -f "$TMP_HSNIP"
  echo "agy hooks.json 병합 완료: $AGY_HOOKS"
fi

# 6. PATH 안내 (특히 macOS 기본 PATH에 ~/.local/bin 이 없는 경우)
if [[ ":${PATH}:" != *":${HOME}/.local/bin:"* ]]; then
  echo ""
  echo "[안내] 현재 PATH에 ~/.local/bin 이 없습니다. 아래 한 줄을 ~/.zshrc (macOS) 또는 ~/.bashrc (Linux/WSL)에 추가하세요:"
  echo '  export PATH="$HOME/.local/bin:$PATH"'
fi

echo ""
echo "설치가 완료되었습니다! (감지된 OS: ${OS_TYPE})"
echo "어느 폴더에서든 'at' (도움말: 'at help')을 입력해 바로 시작하세요."
