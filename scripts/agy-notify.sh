#!/usr/bin/env bash
# ==============================================================================
# agy-notify.sh : Linux(notify-send) · macOS(osascript) · Windows/WSL 통합 데스크톱 알림
# 사용법: agy-notify.sh "<제목>" "<내용>"
# ==============================================================================
set -euo pipefail

TITLE="${1:-Antigravity CLI}"
BODY="${2:-}"

[[ "${AGY_TMUX_NO_NOTIFY:-0}" == "1" ]] && exit 0

case "$(uname -s 2>/dev/null || echo Linux)" in
  Darwin*)
    if command -v osascript >/dev/null 2>&1; then
      # 따옴표·백슬래시 이스케이프 후 macOS 알림센터 발송
      ESC_TITLE="$(printf '%s' "$TITLE" | sed 's/\\/\\\\/g; s/"/\\"/g')"
      ESC_BODY="$(printf '%s' "$BODY" | sed 's/\\/\\\\/g; s/"/\\"/g')"
      osascript -e "display notification \"${ESC_BODY}\" with title \"${ESC_TITLE}\"" >/dev/null 2>&1 || true
    fi
    ;;
  MINGW*|MSYS*|CYGWIN*)
    if command -v powershell.exe >/dev/null 2>&1; then
      powershell.exe -NoProfile -Command "[console]::beep(800,150)" >/dev/null 2>&1 || true
    fi
    ;;
  Linux*)
    if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qiE "microsoft|wsl" /proc/version 2>/dev/null; then
      if command -v wsl-notify-send.exe >/dev/null 2>&1; then
        wsl-notify-send.exe --category "Antigravity CLI" "$TITLE - $BODY" >/dev/null 2>&1 || true
      elif command -v powershell.exe >/dev/null 2>&1; then
        # 비동기로 가벼운 Windows 알림 (BurntToast가 없어도 동작하는 기본 BalloonTip)
        nohup powershell.exe -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms; \$n=New-Object System.Windows.Forms.NotifyIcon; \$n.Icon=[System.Drawing.SystemIcons]::Information; \$n.Visible=\$true; \$n.ShowBalloonTip(4000, '${TITLE//\'/\'\'}', '${BODY//\'/\'\'}', [System.Windows.Forms.ToolTipIcon]::Info); Start-Sleep -Seconds 5; \$n.Dispose()" >/dev/null 2>&1 &
      fi
    elif command -v notify-send >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]]; then
      notify-send -a "Antigravity CLI" "$TITLE" "$BODY" >/dev/null 2>&1 || true
    fi
    ;;
esac
