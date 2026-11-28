<#
.SYNOPSIS
    Windows(WSL2) 환경에서 agy-tmux를 원클릭으로 설치하는 PowerShell 도우미
.DESCRIPTION
    1) WSL2 설치 여부를 확인하고,
    2) 기본 WSL2 배포판 안에 tmux, jq, fzf, python3, git이 없으면 자동 설치를 안내/진행하며,
    3) GitHub(kimjiho680629/agy-tmux)에서 저장소를 클론해 install.sh --with-agy-config를 실행합니다.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\windows\install-wsl.ps1
#>
param(
    [string]$Distro = "",
    [string]$RepoUrl = "https://github.com/kimjiho680629/agy-tmux.git",
    [switch]$WithAgyConfig = $true
)

$ErrorActionPreference = "Stop"

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  agy-tmux Windows (WSL2) 원클릭 설치 도우미" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    Write-Host "[오류] WSL2가 설치되어 있지 않습니다." -ForegroundColor Red
    Write-Host "관리자 권한 PowerShell에서 아래 명령을 실행한 뒤 PC를 재부팅하세요:" -ForegroundColor Yellow
    Write-Host "  wsl --install" -ForegroundColor White
    exit 1
}

$wslArgs = @()
if ($Distro -ne "") {
    $wslArgs += @("-d", $Distro)
}

$installFlag = if ($WithAgyConfig) { "--with-agy-config" } else { "" }

$bashScript = @"
set -euo pipefail
echo "=== [1/3] 필수 도구 확인 (tmux, jq, fzf, python3, git) ==="
MISSING=""
for c in tmux jq fzf python3 git; do
  command -v "\$c" >/dev/null 2>&1 || MISSING="\$MISSING \$c"
done
if [ -n "\$MISSING" ]; then
  echo "누락된 패키지:\$MISSING"
  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update && sudo apt-get install -y \$MISSING
  elif command -v pacman >/dev/null 2>&1; then
    sudo pacman -S --needed --noconfirm \$MISSING
  elif command -v dnf >/dev/null 2>&1; then
    sudo dnf install -y \$MISSING
  else
    echo "패키지 매니저를 자동 감지하지 못했습니다. 수동 설치 후 다시 실행하세요:\$MISSING"
    exit 1
  fi
fi

echo "=== [2/3] agy-tmux 저장소 클론 / 최신화 ==="
TARGET="\$HOME/.local/share/agy-tmux"
mkdir -p "\$HOME/.local/share"
if [ -d "\$TARGET/.git" ]; then
  git -C "\$TARGET" pull --ff-only
elif [ ! -e "\$TARGET" ]; then
  git clone "$RepoUrl" "\$TARGET"
fi

echo "=== [3/3] install.sh 실행 ==="
bash "\$TARGET/install.sh" $installFlag
"@

& wsl.exe @wslArgs -- bash -lc $bashScript

Write-Host ""
Write-Host "설치가 완료되었습니다!" -ForegroundColor Green
Write-Host "• WSL2 터미널(또는 Windows Terminal)에서 'at' 을 입력해 바로 시작하세요." -ForegroundColor White
Write-Host "• Windows CMD/PowerShell에서 바로 쓰려면 windows\at.cmd 폴더를 PATH에 추가하세요." -ForegroundColor Gray
