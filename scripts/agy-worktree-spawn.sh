#!/usr/bin/env bash
# ==============================================================================
# agy-worktree-spawn.sh : Git Worktree + 독립 tmux 창 + 격리 agy 에이전트 병렬 작업 도구
# 사용법:
#   agy-worktree-spawn.sh create <작업명> [--base <브랜치>] [--session <세션>] [--cmd <명령>] [-L <소켓>]
#   agy-worktree-spawn.sh list [--repo <경로>]
#   agy-worktree-spawn.sh clean <작업명> [--session <세션>] [-L <소켓>]
# ==============================================================================
set -euo pipefail

ACTION="${1:-help}"
shift || true

TASK_NAME=""
BASE_BRANCH=""
REPO_DIR="$(pwd)"
SESSION=""
SOCKET="${AGY_TMUX_SOCKET:-}"
AGY_CMD="agy"
YOLO=0

usage() {
  cat <<'EOF'
사용법:
  agy-worktree-spawn.sh create <작업명> [옵션]
  agy-worktree-spawn.sh list [--repo <경로>]
  agy-worktree-spawn.sh clean <작업명> [옵션]

옵션:
  --repo <경로>       대상 Git 저장소 경로 (기본: 현재 디렉토리)
  --base <브랜치>     기준 브랜치/커밋 (기본: HEAD)
  --session <세션명>  tmux 창을 생성할 대상 세션 (기본: 현재 tmux 세션)
  --yolo              agy --dangerously-skip-permissions 로 실행
  --cmd <명령어>      agy 대신 실행할 사용자 정의 명령 (검증용)
  -L, --socket <소켓> 격리된 tmux 소켓 지정
EOF
}

if [[ "$ACTION" == "help" || "$ACTION" == "-h" || "$ACTION" == "--help" ]]; then
  usage
  exit 0
fi

if [[ "$ACTION" == "create" || "$ACTION" == "clean" ]]; then
  TASK_NAME="${1:-}"
  if [[ -z "$TASK_NAME" || "$TASK_NAME" == -* ]]; then
    echo "오류: 작업명(브랜치 접미사)을 지정하세요." >&2
    exit 1
  fi
  shift
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO_DIR="$2"; shift 2 ;;
    --base) BASE_BRANCH="$2"; shift 2 ;;
    --session) SESSION="$2"; shift 2 ;;
    --yolo) YOLO=1; shift ;;
    --cmd) AGY_CMD="$2"; shift 2 ;;
    -L|--socket) SOCKET="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "알 수 없는 옵션: $1" >&2; exit 1 ;;
  esac
done

tmux_cmd() {
  if [[ -n "$SOCKET" ]]; then
    tmux -L "$SOCKET" "$@"
  else
    tmux "$@"
  fi
}

REPO_ROOT="$(git -C "$REPO_DIR" rev-parse --show-toplevel 2>/dev/null)" || {
  echo "오류: Git 저장소가 아닙니다: $REPO_DIR" >&2
  exit 1
}

REPO_NAME="$(basename "$REPO_ROOT")"
WORKTREE_ROOT="$(dirname "$REPO_ROOT")/.agy-worktrees/${REPO_NAME}"
SAFE_TASK="$(echo "$TASK_NAME" | tr '/ ' '--' | tr -cd '[:alnum:]_-')"
BRANCH_NAME="agy/${SAFE_TASK}"
WT_PATH="${WORKTREE_ROOT}/${SAFE_TASK}"
WIN_NAME="wt-${SAFE_TASK}"

case "$ACTION" in
  list)
    git -C "$REPO_ROOT" worktree list
    ;;

  create)
    mkdir -p "$WORKTREE_ROOT"

    if [[ -d "$WT_PATH" ]]; then
      echo "기존 worktree 재사용: $WT_PATH"
    else
      if git -C "$REPO_ROOT" show-ref --verify --quiet "refs/heads/${BRANCH_NAME}"; then
        git -C "$REPO_ROOT" worktree add "$WT_PATH" "$BRANCH_NAME"
      else
        if [[ -n "$BASE_BRANCH" ]]; then
          git -C "$REPO_ROOT" worktree add -b "$BRANCH_NAME" "$WT_PATH" "$BASE_BRANCH"
        else
          git -C "$REPO_ROOT" worktree add -b "$BRANCH_NAME" "$WT_PATH"
        fi
      fi
    fi

    if [[ "$YOLO" -eq 1 && "$AGY_CMD" == "agy" ]]; then
      AGY_CMD="agy --dangerously-skip-permissions"
    fi

    if [[ -n "$SESSION" ]]; then
      TARGET_SESS="$SESSION"
    elif [[ -n "${TMUX:-}" ]]; then
      TARGET_SESS="$(tmux_cmd display-message -p '#S')"
    else
      echo "오류: tmux 내부가 아니며 --session도 지정되지 않았습니다." >&2
      exit 1
    fi

    PANE_LEFT="$(tmux_cmd new-window -d -t "=${TARGET_SESS}" -n "$WIN_NAME" -c "$WT_PATH" -P -F "#{pane_id}")"
    PANE_RIGHT="$(tmux_cmd split-window -h -p 38 -t "$PANE_LEFT" -c "$WT_PATH" -P -F "#{pane_id}")"

    tmux_cmd set-option -p -t "$PANE_LEFT" @agy_badge "🌿 WT:${SAFE_TASK}"
    tmux_cmd set-option -p -t "$PANE_RIGHT" @agy_badge "⚡ SHELL:${SAFE_TASK}"

    tmux_cmd send-keys -t "$PANE_LEFT" "$AGY_CMD" C-m
    tmux_cmd send-keys -t "$PANE_RIGHT" "git status -sb" C-m

    echo "CREATED_WORKTREE:${WT_PATH}"
    echo "BRANCH:${BRANCH_NAME}"
    echo "WINDOW:${TARGET_SESS}:${WIN_NAME}"
    ;;

  clean)
    if [[ -n "$SESSION" ]]; then
      tmux_cmd kill-window -t "=${SESSION}:${WIN_NAME}" 2>/dev/null || true
    elif [[ -n "${TMUX:-}" ]]; then
      CURR_SESS="$(tmux_cmd display-message -p '#S')"
      tmux_cmd kill-window -t "=${CURR_SESS}:${WIN_NAME}" 2>/dev/null || true
    fi

    if [[ -d "$WT_PATH" ]]; then
      git -C "$REPO_ROOT" worktree remove --force "$WT_PATH"
    fi
    git -C "$REPO_ROOT" worktree prune
    git -C "$REPO_ROOT" branch -D "$BRANCH_NAME" 2>/dev/null || true
    echo "CLEANED:${WT_PATH}"
    ;;

  *)
    echo "알 수 없는 동작: $ACTION" >&2
    usage >&2
    exit 1
    ;;
esac
