# Xích Bích Việt hoá:  irm https://raw.githubusercontent.com/djjamesbond93/redcliff-vi/main/install.ps1 | iex
& {
    $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = 3072
    $store = if ($env:XB_STORE) { $env:XB_STORE } else { "$env:LOCALAPPDATA\RedCliff-Vietnamese" }
    $web = if ($env:XB_WEB) { $env:XB_WEB } else { 'https://raw.githubusercontent.com' }
    $run = "$store\Run.cmd"
    try {
        [void][IO.Directory]::CreateDirectory($store)
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri "$web/djjamesbond93/redcliff-vi/main/Run.cmd" -OutFile "$run.new"
        Move-Item -LiteralPath "$run.new" -Destination $run -Force
    } catch {
        Write-Host 'Không tải được Run.cmd, kiểm tra lại mạng.' -ForegroundColor Yellow
        if (-not (Test-Path -LiteralPath $run)) { return }   # có bản tải lần trước thì dùng tiếp
    }
    & $run @args
} @args
