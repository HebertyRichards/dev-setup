@echo off
rem Ambiente de desenvolvimento no Windows: PHP corrigido + Composer, Node 22/24/26 (nvm) + pnpm, MariaDB,
rem PostgreSQL, Redis (Memurai), Python, Claude Code com as skills e regras do dev-setup, e T3 Code (pule com -SkipT3Code).
rem Docker Desktop so se voce pedir:  setup-windows.bat -WithDocker
rem Uso: duplo clique, ou  setup-windows.bat -PhpBranch 8.5 -NodeDefault 26
setlocal
rem Pastas do Windows na frente do PATH desta janela: se o PATH da maquina estiver vazio ou sem o
rem System32, nada seria encontrado (erro 9009). O setup conserta o PATH da maquina de vez.
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem;%SystemRoot%\System32\WindowsPowerShell\v1.0;%PATH%"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

rem Sem admin: reabre este .bat elevado (UAC) e sai. fltmc pelo caminho completo so funciona como
rem admin e nao depende do PATH nem do servico Servidor (o "net session" dependia dos dois: sem
rem eles o .bat se achava sem admin para sempre e reabria a janela sem parar).
"%SystemRoot%\System32\fltmc.exe" >nul 2>&1
if errorlevel 1 (
    echo Pedindo permissao de administrador...
    if "%~1"=="" (
        "%PS%" -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    ) else (
        "%PS%" -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs"
    )
    if errorlevel 1 (
        echo Sem permissao de administrador o setup nao consegue instalar.
        pause
    )
    exit /b
)

"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup-windows.ps1" %*
set "rc=%errorlevel%"
echo.
if not "%rc%"=="0" echo O setup terminou com erro (codigo %rc%). Log completo: %TEMP%\dev-setup\setup.log
pause
exit /b %rc%
