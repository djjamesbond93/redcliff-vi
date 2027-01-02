# Gỡ Xích Bích Việt hoá:  irm https://raw.githubusercontent.com/djjamesbond93/redcliff-vi/main/uninstall.ps1 | iex
& {
    $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = 3072
    $web = if ($env:XB_WEB) { $env:XB_WEB } else { 'https://raw.githubusercontent.com' }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) 'redcliff-uninstall.ps1'   # để ngoài thư mục sắp xoá
    try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri "$web/djjamesbond93/redcliff-vi/main/run.ps1" -OutFile $tmp }
    catch { Write-Host 'Không tải được, kiểm tra lại mạng.' -ForegroundColor Yellow; return }
    $env:XB_REPO = 'djjamesbond93/redcliff-vi'
    try { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tmp @args -Uninstall }
    finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
} @args
