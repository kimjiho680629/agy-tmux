#!/usr/bin/env bash
# ==============================================================================
# agy-clip-copy.sh : Linux(Wayland/X11) · macOS(pbcopy) · Windows/WSL(clip.exe) 통합 클립보드 복사
# ==============================================================================
set -euo pipefail

DATA="$(cat)"
[[ -z "$DATA" ]] && exit 0

OS_TYPE="linux"
case "$(uname -s 2>/dev/null || echo Linux)" in
  Darwin*) OS_TYPE="macos" ;;
  MINGW*|MSYS*|CYGWIN*) OS_TYPE="msys" ;;
  Linux*)
    if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qiE "microsoft|wsl" /proc/version 2>/dev/null; then
      OS_TYPE="wsl"
    fi
    ;;
esac

case "$OS_TYPE" in
  macos)
    if command -v pbcopy >/dev/null 2>&1; then
      printf '%s' "$DATA" | pbcopy
      exit 0
    fi
    ;;
  wsl|msys)
    # Windows에서 UTF-8 한글이 깨지지 않도록 UTF-16LE 변환 후 clip.exe 또는 PowerShell 사용
    if command -v clip.exe >/dev/null 2>&1; then
      if command -v iconv >/dev/null 2>&1; then
        printf '%s' "$DATA" | iconv -f UTF-8 -t UTF-16LE 2>/dev/null | clip.exe && exit 0
      fi
      printf '%s' "$DATA" | clip.exe && exit 0
    elif command -v powershell.exe >/dev/null 2>&1; then
      printf '%s' "$DATA" | powershell.exe -NoProfile -Command '$Input | Set-Clipboard' >/dev/null 2>&1 && exit 0
    fi
    ;;
  linux)
    if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy >/dev/null 2>&1; then
      printf '%s' "$DATA" | wl-copy 2>/dev/null && exit 0
    fi
    if [[ -n "${DISPLAY:-}" ]]; then
      if command -v xclip >/dev/null 2>&1; then
        printf '%s' "$DATA" | xclip -selection clipboard 2>/dev/null && exit 0
      elif command -v xsel >/dev/null 2>&1; then
        printf '%s' "$DATA" | xsel --clipboard --input 2>/dev/null && exit 0
      fi
    fi
    ;;
esac

# 최후 폴백: OSC 52 터미널 클립보드 시퀀스 (원격 SSH·지원 터미널용)
if command -v base64 >/dev/null 2>&1; then
  B64="$(printf '%s' "$DATA" | base64 | tr -d '\r\n')"
  printf '\033]52;c;%s\a' "$B64" > /dev/tty 2>/dev/null || true
fi
