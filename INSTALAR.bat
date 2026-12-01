@echo off
:: ============================================================
::  KIT LABORATORIO - Instalacao online
::  Extraia o ZIP antes (botao direito > Extrair tudo) e
::  de dois cliques neste arquivo.
:: ============================================================
setlocal
cd /d "%~dp0"

if not exist "%~dp0instalar.ps1" (
    echo.
    echo  O arquivo instalar.ps1 nao foi encontrado.
    echo  Voce provavelmente abriu o INSTALAR.bat de dentro do ZIP.
    echo  Feche esta janela, clique com o botao direito no ZIP,
    echo  escolha "Extrair tudo" e rode o INSTALAR.bat da pasta extraida.
    echo.
    pause
    exit /b 1
)

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Solicitando permissao de administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1"
echo.
pause
