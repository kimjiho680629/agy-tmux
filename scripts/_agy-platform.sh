#!/usr/bin/env bash
# ==============================================================================
# _agy-platform.sh : Linux · macOS · Windows(WSL2/MSYS2) 공용 크로스 플랫폼 헬퍼
# - macOS 기본 Bash 3.2 ~ Linux Bash 5.x 호환 (mapfile, readlink -f, GNU date/flock 미의존)
# ==============================================================================

# 심볼릭 링크를 끝까지 추적해 실제 절대 경로 반환 (POSIX 호환, macOS/Linux/WSL/MSYS2)
agy_resolve_path() {
  local target="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$target" 2>/dev/null && return 0
  fi
  local dir base link
  while [[ -L "$target" ]]; do
    dir="$(cd -P "$(dirname "$target")" && pwd)"
    link="$(readlink "$target")"
    if [[ "$link" == /* ]]; then
      target="$link"
    else
      target="${dir}/${link}"
    fi
  done
  dir="$(cd -P "$(dirname "$target")" && pwd)"
  base="$(basename "$target")"
  printf '%s/%s\n' "$dir" "$base"
}

# 현재 실행 환경 OS 감지: macos | wsl | msys | linux
agy_detect_os() {
  case "$(uname -s 2>/dev/null || echo Linux)" in
    Darwin*)
      echo "macos"
      ;;
    MINGW*|MSYS*|CYGWIN*)
      echo "msys"
      ;;
    Linux*)
      if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qiE "microsoft|wsl" /proc/version 2>/dev/null; then
        echo "wsl"
      else
        echo "linux"
      fi
      ;;
    *)
      echo "linux"
      ;;
  esac
}

# UTC ISO-8601 문자열(예: 2026-12-04T04:34:47Z)을 Unix Epoch 초로 변환
agy_iso_to_epoch() {
  local iso="$1"
  [[ -z "$iso" || "$iso" == "null" ]] && { echo 0; return 0; }
  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import sys
from datetime import datetime, timezone
s = sys.argv[1].strip()
if s.endswith("Z"):
    s = s[:-1] + "+00:00"
try:
    dt = datetime.fromisoformat(s)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    print(int(dt.timestamp()))
except Exception:
    print(0)
' "$iso" 2>/dev/null && return 0
  fi
  # GNU date
  if date -d "$iso" +%s >/dev/null 2>&1; then
    date -d "$iso" +%s
    return 0
  fi
  # macOS BSD date
  local clean="${iso%Z}"
  date -j -u -f "%Y-%m-%dT%H:%M:%S" "$clean" +%s 2>/dev/null || echo 0
}

# Unix Epoch 초를 현재 시스템 로컬 타임존 포맷으로 출력
agy_format_epoch_local() {
  local ep="$1" fmt="$2"
  [[ -z "$ep" || "$ep" == "0" ]] && return 0
  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import sys
from datetime import datetime
ep = int(sys.argv[1])
fmt = sys.argv[2]
print(datetime.fromtimestamp(ep).astimezone().strftime(fmt))
' "$ep" "$fmt" 2>/dev/null && return 0
  fi
  if date -d "@${ep}" "+${fmt}" >/dev/null 2>&1; then
    date -d "@${ep}" "+${fmt}"
    return 0
  fi
  date -r "$ep" "+${fmt}" 2>/dev/null || true
}

# UTC ISO-8601 문자열을 로컬 시간 포맷 문자열로 변환
agy_format_iso_local() {
  local iso="$1" fmt="$2"
  local ep
  ep="$(agy_iso_to_epoch "$iso")"
  [[ "$ep" -le 0 ]] && return 0
  agy_format_epoch_local "$ep" "$fmt"
}

# 크로스 플랫폼 타임아웃 실행 (timeout / gtimeout / python3 폴백)
agy_run_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout "$secs" "$@"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c '
import subprocess, sys
secs = float(sys.argv[1])
cmd = sys.argv[2:]
try:
    r = subprocess.run(cmd, timeout=secs)
    sys.exit(r.returncode)
except subprocess.TimeoutExpired:
    sys.exit(124)
' "$secs" "$@"
  else
    "$@"
  fi
}

# 크로스 플랫폼 비차단(non-blocking) 락 획득 (flock 불필요, POSIX mkdir 원자 연산)
agy_acquire_lock() {
  local lock_dir="$1"
  local stale_sec="${2:-120}"
  if mkdir "$lock_dir" 2>/dev/null; then
    printf '%s\n%s\n' "$$" "$(date +%s)" > "${lock_dir}/owner" 2>/dev/null || true
    return 0
  fi
  # 죽은 프로세스이거나 오래된 stale 락이면 안전 회수 후 1회 재시도
  if [[ -f "${lock_dir}/owner" ]]; then
    local old_pid old_ts now_ts
    old_pid="$(sed -n '1p' "${lock_dir}/owner" 2>/dev/null || echo 0)"
    old_ts="$(sed -n '2p' "${lock_dir}/owner" 2>/dev/null || echo 0)"
    now_ts="$(date +%s)"
    if [[ "$old_pid" =~ ^[0-9]+$ && "$old_pid" -gt 0 ]] && ! kill -0 "$old_pid" 2>/dev/null; then
      rm -rf "$lock_dir" 2>/dev/null || true
    elif [[ "$old_ts" =~ ^[0-9]+$ && $((now_ts - old_ts)) -ge "$stale_sec" ]]; then
      rm -rf "$lock_dir" 2>/dev/null || true
    fi
    if mkdir "$lock_dir" 2>/dev/null; then
      printf '%s\n%s\n' "$$" "$(date +%s)" > "${lock_dir}/owner" 2>/dev/null || true
      return 0
    fi
  fi
  return 1
}

agy_release_lock() {
  local lock_dir="$1"
  rm -rf "$lock_dir" 2>/dev/null || true
}

# 기본 프로젝트 탐색 경로 자동 결정
agy_default_projects_dir() {
  if [[ -n "${AGY_PROJECTS_DIR:-}" && -d "${AGY_PROJECTS_DIR}" ]]; then
    printf '%s\n' "$AGY_PROJECTS_DIR"
    return 0
  fi
  local d
  for d in "$HOME/Projects" "$HOME/projects" "$HOME/workspace" "$HOME/dev" "$HOME"; do
    if [[ -d "$d" ]]; then
      printf '%s\n' "$d"
      return 0
    fi
  done
  pwd
}
