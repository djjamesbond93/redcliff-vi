@echo off
setlocal
chcp 65001 >nul
set "XB_DIR=%~dp0"
set "XB_SELF=%~f0"
set "XB_REPO=djjamesbond93/redcliff-vi"
if not defined XB_STORE set "XB_STORE=%LOCALAPPDATA%\RedCliff-Vietnamese"
rem Dang o thu muc release/ cua nguoi lam ban dich: dung ban ngay do
set "XB_RUN=%~dp0run.ps1"
if exist "%~dp0manifest.json" if exist "%XB_RUN%" goto chay
set "XB_RUN=%XB_STORE%\run.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; $p=$env:XB_RUN; $a=$env:XB_WEB; if (-not $a) { $a='https://raw.githubusercontent.com' }; [Net.ServicePointManager]::SecurityProtocol=3072; try { [void][IO.Directory]::CreateDirectory((Split-Path $p)); Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 -Uri ($a+'/'+$env:XB_REPO+'/main/run.ps1') -OutFile ($p+'.new') -ErrorAction Stop; Move-Item -LiteralPath ($p+'.new') -Destination $p -Force } catch { Write-Host 'Khong ket noi duoc GitHub, kiem tra lai mang.' }"
if exist "%XB_RUN%" goto chay
echo Lan dau chay can co mang. Kiem tra mang roi chay lai.
pause
exit /b 1
:chay
powershell -NoProfile -ExecutionPolicy Bypass -File "%XB_RUN%" %*
set KQ=%errorlevel%
if not "%KQ%"=="0" if not defined XB_KHONG_DUNG pause
exit /b %KQ%
