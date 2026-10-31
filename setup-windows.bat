@echo off
rem Ambiente de desenvolvimento no Windows: PHP corrigido + Composer, Node 22/24/26 (nvm) + pnpm, MariaDB,
rem Python, Claude Code com as skills e regras do dev-setup, e T3 Code (pule com -SkipT3Code).
rem Uso: duplo clique, ou  setup-windows.bat -PhpBranch 8.5 -NodeDefault 26
setlocal
rem Caminho completo: funciona mesmo se a pasta do PowerShell tiver sumido do PATH (erro 9009)
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

rem Sem admin: reabre este .bat elevado (UAC) e sai
net session >nul 2>&1
if errorlevel 1 (
    echo Pedindo permissao de administrador...
    if "%~1"=="" (
        "%PS%" -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    ) else (
        "%PS%" -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs"
    )
    exit /b
)

"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup-windows.ps1" %*
set "rc=%errorlevel%"
echo.
if not "%rc%"=="0" echo O setup terminou com erro (codigo %rc%).
pause
exit /b %rc%
