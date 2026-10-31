@echo off
rem Atualiza o dev-setup: baixa a versao nova (git pull) e roda o setup de novo, que aplica
rem as mudancas na maquina. Uso: duplo clique, ou  update-windows.bat -PhpBranch 8.5 -SkipT3Code
rem Tudo numa linha so: o git pull pode trocar este arquivo enquanto ele roda, e o cmd le o
rem .bat aos poucos. Com a linha inteira ja lida, o que vem depois dela nao importa.
rem PowerShell pelo caminho completo: funciona mesmo se a pasta dele tiver sumido do PATH (erro 9009).
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0update-windows.ps1" %* & pause & exit /b
