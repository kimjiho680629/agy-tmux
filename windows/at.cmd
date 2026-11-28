@echo off
REM ============================================================================
REM at.cmd : Windows CMD / PowerShell에서 바로 'at' 을 치면 WSL2의 agy-tmux 실행
REM 현재 Windows 디렉토리를 WSL 경로로 자동 매핑해 작업실을 열어줍니다.
REM ============================================================================
setlocal
where wsl.exe >nul 2>&1
if errorlevel 1 (
    echo [오류] WSL2가 설치되어 있지 않습니다. 관리자 PowerShell에서 'wsl --install'을 실행하세요.
    exit /b 1
)
wsl.exe -- bash -lc "~/.local/bin/at %*"
endlocal
