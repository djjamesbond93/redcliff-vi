# Bản Việt hoá Xích Bích: tìm game (chưa có thì tải cả game), cập nhật bản Việt, cài, rồi mở game. Tất cả nằm trong file này.
# Người chơi chạy Run.cmd: nó tải file này từ kho phát hành mỗi lần mở, mất mạng thì dùng bản đã tải.
#   Run.cmd [thư-mục-game] [-NoPlay] [-Uninstall] [-BoQuaKiemTra]
#   -NoPlay: cài xong không mở game; -Uninstall: xoá cả game và những gì file này đã tạo (có hỏi trước, chọn No thì giữ game); -BoQuaKiemTra: ghi đè cả file lạ (vẫn sao lưu)
# Nằm cạnh manifest.json (thư mục release/ lúc làm bản dịch) thì cài bản ở ngay đó, không hỏi mạng.
param([string]$Game, [switch]$Uninstall, [switch]$NoPlay, [switch]$BoQuaKiemTra)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$dev = Test-Path -LiteralPath "$PSScriptRoot\manifest.json"
$web = "$(if ($env:XB_WEB) { $env:XB_WEB } else { 'https://raw.githubusercontent.com' })/$env:XB_REPO"
$store = if ($env:XB_STORE) { $env:XB_STORE } else { Join-Path $env:LOCALAPPDATA 'RedCliff-Vietnamese' }   # nhớ thư mục game
$title = 'Xích Bích - Việt hoá'
$utf8 = New-Object Text.UTF8Encoding $false
function Get-Sha($p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLower() }
function Read-Json($p) { [IO.File]::ReadAllText($p) | ConvertFrom-Json }
function Test-Game($d) { [bool]$d -and (Test-Path -LiteralPath "$d\element\elementclient.exe") -and (Test-Path -LiteralPath "$d\wmgplaunch\wmgl.exe") -and (Test-Path -LiteralPath "$d\config\element\version.sw") }
function Get-GameVersion($d) { ([IO.File]::ReadAllText("$d\config\element\version.sw").Trim() -split '\s+')[0] }

# Câu báo lỗi của Windows là tiếng Anh: đổi các lỗi hay gặp sang tiếng Việt
function Get-Loi($err) {
    for ($e = $err.Exception; $e; $e = $e.InnerException) {
        if ($e -is [Net.WebException]) {
            if ($e.Response) {
                $ma = [int]$e.Response.StatusCode
                if ($ma -eq 404) { return 'không thấy file trên kho' }
                if ($ma -eq 429 -or $ma -eq 403) { return "GitHub tạm chặn vì tải quá nhiều (mã $ma)" }
                return "GitHub báo lỗi (mã $ma)"
            }
            switch ("$($e.Status)") {
                'Timeout' { return 'GitHub trả lời quá chậm' }
                'NameResolutionFailure' { return 'không có mạng hoặc không tìm thấy máy chủ GitHub' }
                'ConnectFailure' { return 'không kết nối được tới GitHub' }
                { $_ -in 'TrustFailure', 'SecureChannelFailure' } { return 'không tạo được kết nối bảo mật, kiểm tra lại ngày giờ của máy' }
            }
            return 'mất kết nối giữa chừng'
        }
        if ($e -is [Net.Sockets.SocketException]) { return 'mất kết nối giữa chừng' }
        if ($e -is [UnauthorizedAccessException]) { return 'không có quyền ghi vào thư mục này' }
        if ($e -is [IO.IOException] -and ($e.HResult -band 0xFFFF) -in 39, 112) { return 'ổ đĩa đã đầy' }
        $cuoi = $e
    }
    $cuoi.Message
}

# ---------- Tìm game ----------
function Find-Game {
    $save = "$store\game.txt"
    if (Test-Path -LiteralPath $save) { $d = [IO.File]::ReadAllText($save).Trim(); if (Test-Game $d) { return $d } }
    # Run.cmd (hoặc release/) nằm trong game, hay nằm cạnh game
    $near = if ($dev) { Split-Path $PSScriptRoot } elseif ($env:XB_DIR) { $env:XB_DIR.TrimEnd('\') }
    if ($near) { foreach ($d in @($near) + @(Get-ChildItem -LiteralPath "$near\" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })) { if (Test-Game $d) { return $d } } }
    Write-Host 'Đang tìm thư mục game...'
    # Bộ cài gốc ghi trong registry, rồi tới các chỗ hay cài trên mọi ổ đĩa
    $key = Get-Item -LiteralPath 'Registry::HKEY_CLASSES_ROOT\ChiBiUpdatePack\Shell\Open\command' -ErrorAction SilentlyContinue
    if ($key -and $key.GetValue('') -match '^"?(.+?)\\patcher\\patcher\.exe' -and (Test-Game $Matches[1])) { return $Matches[1] }
    foreach ($v in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
        foreach ($a in Get-ChildItem -LiteralPath $v.RootDirectory.FullName -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^(Windows|ProgramData|Users|\$)' }) {
            if (Test-Game $a.FullName) { return $a.FullName }
            foreach ($b in Get-ChildItem -LiteralPath $a.FullName -Directory -ErrorAction SilentlyContinue) {
                if (Test-Game $b.FullName) { return $b.FullName }
                if ($a.Name -match 'Program Files|Game|完美|Perfect|WanMei') { foreach ($c in Get-ChildItem -LiteralPath $b.FullName -Directory -ErrorAction SilentlyContinue) { if (Test-Game $c.FullName) { return $c.FullName } } }
            }
        }
    }
}

# Lần đầu chạy: hỏi người dùng. Trả về thư mục game, hoặc $null nếu huỷ
function Select-Game {
    if ($env:XB_TAI) { return Get-Client $env:XB_TAI }   # thử không cần bấm
    $old = Find-Game
    if ($old -and ($dev -or (Test-Path -LiteralPath "$store\game.txt"))) { return $old }
    Add-Type -AssemblyName System.Windows.Forms
    $own = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
    $msg = if ($old) { "Máy đã có game ở:`n$old`n`nYes: cài bản Việt hoá vào game này`nNo: tải cả bộ game mới (khoảng 7 GB) về chỗ khác" }
           else { "Không thấy game trên máy này.`n`nYes: tải cả bộ game đã Việt hoá (khoảng 7 GB)`nNo: tôi có game rồi, để tôi chọn thư mục" }
    $ans = [Windows.Forms.MessageBox]::Show($own, $msg, $title, 'YesNoCancel', 'Question')
    if ($ans -eq 'Cancel') { return $null }
    if ($old -and $ans -eq 'Yes') { return $old }
    $tai = $old -or $ans -eq 'Yes'
    $f = New-Object Windows.Forms.FolderBrowserDialog -Property @{ ShowNewFolderButton = $tai
        Description = $(if ($tai) { 'Chọn nơi đặt game (cần khoảng 17 GB trống lúc cài). Sẽ tạo thư mục RedCliff trong đó.' } else { 'Chọn thư mục game Xích Bích (thư mục có chứa element và wmgplaunch)' }) }
    while ($f.ShowDialog($own) -eq 'OK') {
        if ($tai) { return Get-Client $f.SelectedPath }
        if (Test-Game $f.SelectedPath) { return $f.SelectedPath }
        [void][Windows.Forms.MessageBox]::Show($own, "Không phải thư mục game:`n$($f.SelectedPath)", $title, 'OK', 'Warning')
    }
}

# ---------- Tải từ kho phát hành ----------
# $path: nhánh/đường dẫn. Kho công khai nên không cần đăng nhập
function Open-Url($path) {
    $q = [Net.HttpWebRequest]::Create("$web/$path")
    $q.UserAgent = 'vi-patch-updater'; $q.Timeout = 10000; $q.ReadWriteTimeout = 30000
    $q.GetResponse()
}
function Read-Url($path) {
    $r = Open-Url $path; $sr = New-Object IO.StreamReader $r.GetResponseStream(), ([Text.Encoding]::UTF8)
    try { $sr.ReadToEnd() | ConvertFrom-Json } finally { $sr.Close(); $r.Close() }
}
# Chép thêm một file trên kho vào $out, báo tiến độ chung qua $script:got / $total
function Copy-Url($path, $size, $out, $label, $total) {
    $r = Open-Url $path; $in = $r.GetResponseStream(); $one = 0; $buf = New-Object byte[] 1048576
    try {
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n); $one += $n; $script:got += $n
            $pc = [math]::Floor(1000 * $script:got / $total) / 10
            if ($pc -ne $script:last) { Write-Host -NoNewline ("`r  {0}: {1:N1}% của {2:N1} MB   " -f $label, $pc, ($total / 1MB)); $script:last = $pc }
        }
    } finally { $in.Close(); $r.Close(); if ($one -ne $size) { $script:got -= $one } }
    if ($one -ne $size) { throw "tải $path bị đứt giữa chừng" }
}

# Tải cả game vào $dest\RedCliff, trả về thư mục game. Đứt mạng thì chạy lại là tải tiếp phần còn thiếu
function Get-Client($dest) {
    $final = Join-Path $dest 'RedCliff'; $work = Join-Path $dest 'RedCliff-download'
    if (Test-Path -LiteralPath $final) { throw "đã có thư mục $final. Chọn chỗ khác hoặc đổi tên thư mục đó" }
    $c = Read-Url 'client/client.json'
    New-Item -ItemType Directory -Force $work | Out-Null
    $all = @($c.tool) + @($c.parts); $total = ($all | Measure-Object size -Sum).Sum
    $script:got = 0; $script:last = -1; $con = @()
    foreach ($p in $all) { if (Test-Path -LiteralPath "$work\$($p.name)") { $script:got += $p.size } else { $con += $p } }   # tải đủ và đúng mới được đổi sang tên này
    $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($work))).AvailableFreeSpace
    $need = $total - $script:got + $c.unpacked + 500MB
    if ($free -lt $need) { throw ("ổ đĩa thiếu chỗ: cần {0:N0} GB, còn {1:N0} GB" -f ($need / 1GB), ($free / 1GB)) }
    Write-Host ("Tải game phiên bản {0} vào {1}. Tắt giữa chừng cũng được, chạy lại nó tải tiếp." -f $c.game, $final) -ForegroundColor Green
    foreach ($p in $con) {
        $f = "$work\$($p.name)"
        for ($i = 1; ; $i++) {
            try {
                $out = [IO.File]::Create("$f.tmp")
                try { Copy-Url "client/$($p.name)" $p.size $out 'game' $total } finally { $out.Close() }
                if ((Get-Sha "$f.tmp") -ne $p.sha256) { $script:got -= $p.size; throw "$($p.name) bị hỏng" }
                Move-Item -LiteralPath "$f.tmp" -Destination $f -Force; break
            } catch {
                if ($i -ge 8) { throw "$(Get-Loi $_). Chạy lại để tải tiếp" }
                Write-Host "`n  $(Get-Loi $_), thử lại..." -ForegroundColor Yellow; Start-Sleep ([math]::Min(30, 3 * $i))
            }
        }
    }
    Write-Host "`nĐang giải nén..."
    if (Test-Path -LiteralPath "$work\x") { Remove-Item -LiteralPath "$work\x" -Recurse -Force }
    & "$work\$($c.tool.name)" x "$work\$($c.parts[0].name)" "-o$work\x" -y -bso0 -bsp0 | Out-Host
    if ($LASTEXITCODE) { throw 'giải nén bị lỗi' }
    foreach ($f in 'Play.bat', 'README.txt') { Remove-Item -LiteralPath "$work\x\RedCliff\$f" -ErrorAction SilentlyContinue }   # cách mở cũ
    Move-Item -LiteralPath "$work\x\RedCliff" -Destination $final
    Remove-Item -LiteralPath $work -Recurse -Force
    "$final\game"
}

# Bản Việt để cạnh thư mục game; không ghi được ở đó (ví dụ Program Files) thì để trong thư mục của người dùng
function Get-PatchDir($game) {
    $d = Join-Path (Split-Path $game) 'vietnamese-patch'
    try { New-Item -ItemType Directory -Force $d | Out-Null; [IO.File]::WriteAllText("$d\_ghi", ''); Remove-Item -LiteralPath "$d\_ghi" }
    catch { $d = "$store\vietnamese-patch"; New-Item -ItemType Directory -Force $d | Out-Null }
    $d
}

# Kho có bản mới hơn, hoặc ở đây thiếu file, thì chỉ tải các gói có file khác
function Update-Patch($dir) {
    $tmp = "$dir\_update"
    try {
        $now = if (Test-Path -LiteralPath "$dir\manifest.json") { [version](Read-Json "$dir\manifest.json").viet } else { [version]'0.0.0' }
        Write-Host "Kiểm tra bản Việt hoá mới..."
        $list = Read-Url 'main/patch/bundles.json'; $new = [version]$list.viet
        $bundles = @($list.bundles | Where-Object { $_.name -ne 'scripts.zip' -or ($_.files = @($_.files | Where-Object { $_.path -eq 'manifest.json' })) })
        $miss = @($bundles | ForEach-Object { $_.files } | Where-Object { -not (Test-Path -LiteralPath "$dir\$($_.path)") })
        if ($new -lt $now -or ($new -eq $now -and -not $miss)) { Write-Host "  đang có bản mới nhất: $now"; return }
        Write-Host "Tải bản Việt hoá $new (chỉ phần thay đổi):" -ForegroundColor Green
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
        New-Item -ItemType Directory -Force "$tmp\files" | Out-Null
        $todo = @()
        foreach ($b in $bundles) {
            $diff = @($b.files | Where-Object { -not (Test-Path -LiteralPath "$dir\$($_.path)") -or (Get-Sha "$dir\$($_.path)") -ne $_.sha256 })
            if (-not $diff) { continue }
            $script:got = 0; $script:last = -1; $out = [IO.File]::Create("$tmp\b.zip")
            try { foreach ($p in $b.parts) { Copy-Url "main/patch/$($p.name)" $p.size $out ($b.name -replace '\.zip$') ($b.parts | Measure-Object size -Sum).Sum } } finally { $out.Close(); Write-Host '' }
            $zip = [IO.Compression.ZipFile]::OpenRead("$tmp\b.zip")
            try {
                foreach ($f in $diff) {
                    $dst = "$tmp\files\$($f.path)"; New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($f.path.Replace('\', '/')), $dst, $true)
                    if ((Get-Sha $dst) -ne $f.sha256) { throw "file tải về bị hỏng: $($f.path)" }
                    $todo += $f.path
                }
            } finally { $zip.Dispose() }
        }
        # Tải và soát xong hết mới thay; manifest.json chứa số phiên bản nên thay sau cùng, bị ngắt giữa chừng thì lần sau làm lại
        foreach ($p in @($todo | Where-Object { $_ -ne 'manifest.json' }) + @($todo | Where-Object { $_ -eq 'manifest.json' })) {
            New-Item -ItemType Directory -Force (Split-Path "$dir\$p") | Out-Null
            Move-Item -LiteralPath "$tmp\files\$p" -Destination "$dir\$p" -Force
        }
    } catch {
        Write-Host "  Không cập nhật được: $(Get-Loi $_)" -ForegroundColor Yellow
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
}

# ---------- Cài và gỡ ----------
# Launcher chạy quyền admin thì .Path rỗng: hỏi thẳng Windows
function Get-ExePath($proc) {
    $p = $null; try { $p = $proc.Path } catch {}
    if ($p -or $proc.Name -notmatch '^(wmg|patcher|launcher|element)') { return $p }
    if (-not ('Xb.Proc' -as [type])) {
        Add-Type -Namespace Xb -Name Proc -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint a, bool i, int id);
[DllImport("kernel32.dll", CharSet=CharSet.Unicode)] public static extern bool QueryFullProcessImageName(IntPtr h, uint f, System.Text.StringBuilder s, ref uint n);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@
    }
    $h = [Xb.Proc]::OpenProcess(0x1000, $false, $proc.Id)
    if ($h -eq [IntPtr]::Zero) { return $null }
    $sb = New-Object Text.StringBuilder 1024; [uint32]$n = 1024
    if ([Xb.Proc]::QueryFullProcessImageName($h, 0, $sb, [ref]$n)) { $p = $sb.ToString() }
    [void][Xb.Proc]::CloseHandle($h)
    $p
}
function Get-Running($dir) { @(Get-Process | Where-Object { $p = Get-ExePath $_; $p -and $p.StartsWith("$dir\", 'OrdinalIgnoreCase') }) }
# Launcher WMGP còn mở (hay nằm ở khay cạnh đồng hồ) thì tự tắt. Game, patcher đang chạy thì không đụng, chỉ báo.
# Launcher chạy quyền admin nên tắt thường không được thì hỏi quyền; so lại tên trước khi tắt phòng số tiến trình đã sang chương trình khác
function Assert-NotRunning($dir) {
    $running = Get-Running $dir
    $khac = @($running | Where-Object { $_.Name -notlike 'wmg*' })
    if ($running -and -not $khac) {
        Write-Host 'Đang tắt launcher cũ...'
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 700
        $con = Get-Running $dir
        if ($con -and -not $env:XB_KHONG_ADMIN) {
            Write-Host '  Windows hỏi quyền thì bấm Yes...'
            $lenh = "foreach (`$i in $(($con.Id) -join ',')) { Get-Process -Id `$i -ErrorAction SilentlyContinue | Where-Object { `$_.Name -like 'wmg*' } | Stop-Process -Force }"
            try { Start-Process powershell.exe -ArgumentList "-NoProfile -EncodedCommand $([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($lenh)))" -Verb RunAs -WindowStyle Hidden -Wait } catch {}
            Start-Sleep -Milliseconds 700
        }
        $running = Get-Running $dir
        if (-not $running) { Write-Host '  đã tắt.' -ForegroundColor Green }
    }
    if ($running) { throw "Đang chạy: $(($running.Name | Select-Object -Unique) -join ', '). Tắt hẳn đi (cả biểu tượng ở khay cạnh đồng hồ) rồi chạy lại." }
}
# Chép ra file tạm cùng ổ, kiểm mã băm rồi mới thế chỗ: mất điện giữa chừng cũng không hỏng file game
function Copy-Checked($src, $dst, $sha) {
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    $tmp = "$dst.xbtmp"
    try {
        Copy-Item -LiteralPath $src -Destination $tmp -Force
        if ((Get-Sha $tmp) -ne $sha) { throw "Chép bị lỗi: $dst" }
        Move-Item -LiteralPath $tmp -Destination $dst -Force
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
}
# Ghép file Việt hoá vào gói .pck đang có: $src -> $dst (luôn là file mới, không sửa $src). Ghép được cả vào gói gốc lẫn gói đã cài bản Việt
# cũ: file nào giống rồi thì để yên, khác thì ghi vào cuối gói rồi sửa mục lục. Ghi xong đọc lại từ đầu để soát.
# Cấu trúc gói: tools/pack.mjs; cấu trúc .xbp: tools/goi-ghep.mjs
function Merge-Pck($src, $dst, [string[]]$parts) {
    if (-not ('Xb.Pck' -as [type])) {
        Add-Type -TypeDefinition @'
using System; using System.IO; using System.IO.Compression; using System.Collections.Generic; using System.Security.Cryptography; using System.Text;
namespace Xb { public static class Pck {
  const uint K1 = 0xa8937462; const int TAIL = 280, ROW = 276;
  static readonly Encoding Gbk = Encoding.GetEncoding(936);
  class E { public string Name; public byte[] Raw, Row; public uint Off, Size, Packed; }
  class T { public List<E> List = new List<E>(); public byte[] Tail; public long Start, Size; public uint K2; }
  class P { public byte[] Name, Data; public bool New; public uint Size; }
  static byte[] Read(Stream f, long o, long n) {
    var b = new byte[n]; f.Position = o; int d = 0;
    while (d < n) { int k = f.Read(b, d, (int)n - d); if (k <= 0) throw new Exception("gói bị cụt"); d += k; }
    return b;
  }
  static uint U(byte[] b, int o) { return BitConverter.ToUInt32(b, o); }
  static void W(byte[] b, int o, uint v) { BitConverter.GetBytes(v).CopyTo(b, o); }
  static string Key(byte[] b, int n) { return Gbk.GetString(b, 0, n).Replace('/', '\\').ToLowerInvariant(); }
  static byte[] Inflate(byte[] b, int o, int n) {
    using (var d = new DeflateStream(new MemoryStream(b, o + 2, n - 6), CompressionMode.Decompress)) { var m = new MemoryStream(); d.CopyTo(m); return m.ToArray(); }
  }
  static byte[] Deflate(byte[] b) {
    var m = new MemoryStream(); m.WriteByte(0x78); m.WriteByte(0xDA);
    using (var d = new DeflateStream(m, CompressionLevel.Optimal, true)) d.Write(b, 0, b.Length);
    uint x = 1, y = 0; foreach (byte c in b) { x = (x + c) % 65521; y = (y + x) % 65521; }
    m.WriteByte((byte)(y >> 8)); m.WriteByte((byte)y); m.WriteByte((byte)(x >> 8)); m.WriteByte((byte)x);
    return m.ToArray();
  }
  static T Open(Stream f) {
    var t = new T(); t.Size = f.Length;
    if (t.Size < 12 + TAIL || t.Size > uint.MaxValue) throw new Exception("gói có cỡ lạ");
    var h = Read(f, 0, 12);
    if (U(h, 0) != 0x4dca23ef || U(h, 8) != 0x56a089b7 || U(h, 4) != t.Size) throw new Exception("gói sai cấu trúc");
    t.Tail = Read(f, t.Size - TAIL, TAIL); t.Start = U(t.Tail, 8) ^ K1;
    if (t.Start < 12 || t.Start > t.Size - TAIL) throw new Exception("gói sai mục lục");
    var b = Read(f, t.Start, t.Size - TAIL - t.Start); int p = 0; uint c = U(t.Tail, 272);
    for (uint i = 0; i < c; i++) {
      if (p + 8 > b.Length) throw new Exception("mục lục bị cụt");
      uint n = U(b, p) ^ K1, k2 = U(b, p + 4) ^ n;
      if (n < 7 || n > ROW || p + 8 + n > b.Length || (i > 0 && k2 != t.K2)) throw new Exception("mục lục sai cấu trúc");
      t.K2 = k2;
      var e = new E(); e.Row = new byte[8 + n]; Array.Copy(b, p, e.Row, 0, 8 + n);
      if (n == ROW) { e.Raw = new byte[ROW]; Array.Copy(b, p + 8, e.Raw, 0, ROW); } else e.Raw = Inflate(b, p + 8, (int)n);
      if (e.Raw.Length != ROW) throw new Exception("mục lục sai cỡ");
      int z = Array.IndexOf(e.Raw, (byte)0, 0, 260); e.Name = Key(e.Raw, z < 0 ? 260 : z);
      e.Off = U(e.Raw, 260); e.Size = U(e.Raw, 264); e.Packed = U(e.Raw, 268);
      if ((long)e.Off + e.Packed > t.Start) throw new Exception("dữ liệu nằm sau mục lục");
      t.List.Add(e); p += 8 + (int)n;
    }
    if (p != b.Length || c == 0) throw new Exception("mục lục thừa dữ liệu");
    return t;
  }
  static Dictionary<string, P> Load(string[] parts) {
    var r = new Dictionary<string, P>();
    foreach (var f in parts) {
      var b = File.ReadAllBytes(f); int p = 8;
      if (Encoding.ASCII.GetString(b, 0, 4) != "XBP1") throw new Exception("gói Việt hoá sai cấu trúc: " + f);
      for (uint c = U(b, 4); c > 0; c--) {
        var x = new P(); int n = (int)U(b, p); x.Name = new byte[n]; Array.Copy(b, p + 4, x.Name, 0, n); p += 4 + n;
        x.New = b[p] != 0; x.Size = U(b, p + 1); int k = (int)U(b, p + 5); x.Data = new byte[k]; Array.Copy(b, p + 9, x.Data, 0, k); p += 9 + k;
        r.Add(Key(x.Name, n), x);
      }
      if (p != b.Length) throw new Exception("gói Việt hoá thừa dữ liệu: " + f);
    }
    return r;
  }
  static bool Same(byte[] a, byte[] b) { if (a.Length != b.Length) return false; for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false; return true; }
  // Băm phần [12, end) của f, vừa băm vừa chép sang g (nếu có)
  static string Body(Stream f, long end, Stream g) {
    using (var h = SHA256.Create()) {
      var b = new byte[1 << 20]; f.Position = 12; long con = end - 12;
      while (con > 0) { int k = f.Read(b, 0, (int)Math.Min(b.Length, con)); if (k <= 0) throw new Exception("gói bị cụt"); if (g != null) g.Write(b, 0, k); h.TransformBlock(b, 0, k, b, 0); con -= k; }
      h.TransformFinalBlock(b, 0, 0); return BitConverter.ToString(h.Hash);
    }
  }
  static byte[] MakeRow(byte[] raw, uint k2) {
    var z = Deflate(raw); var b = z.Length < ROW ? z : raw; var r = new byte[8 + b.Length];
    W(r, 0, (uint)b.Length ^ K1); W(r, 4, (uint)b.Length ^ k2); b.CopyTo(r, 8); return r;
  }
  public static int Merge(string src, string dst, string[] parts) {
    var add = Load(parts); int doi = 0; T t; string body; long start; int count;
    using (var f = new FileStream(src, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
    using (var g = new FileStream(dst, FileMode.Create, FileAccess.ReadWrite, FileShare.None, 1 << 20)) {
      t = Open(f); start = t.Start; g.Write(Read(f, 0, 12), 0, 12); body = Body(f, start, g);
      var con = new Dictionary<string, P>(add);
      foreach (var e in t.List) {
        P x; if (!add.TryGetValue(e.Name, out x)) continue;
        con.Remove(e.Name);
        if (e.Size == x.Size && e.Packed == x.Data.Length && Same(Read(f, e.Off, e.Packed), x.Data)) continue;
        W(e.Raw, 260, (uint)g.Position); W(e.Raw, 264, x.Size); W(e.Raw, 268, (uint)x.Data.Length);
        g.Write(x.Data, 0, x.Data.Length); e.Row = MakeRow(e.Raw, t.K2); doi++;
      }
      foreach (var x in con) {
        if (!x.Value.New) throw new Exception("gói của game thiếu file: " + x.Key);
        var e = new E(); e.Raw = new byte[ROW]; x.Value.Name.CopyTo(e.Raw, 0);
        W(e.Raw, 260, (uint)g.Position); W(e.Raw, 264, x.Value.Size); W(e.Raw, 268, (uint)x.Value.Data.Length);
        g.Write(x.Value.Data, 0, x.Value.Data.Length); e.Row = MakeRow(e.Raw, t.K2); t.List.Add(e); doi++;
      }
      long tb = g.Position; foreach (var e in t.List) g.Write(e.Row, 0, e.Row.Length);
      if (g.Position + TAIL > uint.MaxValue) throw new Exception("gói quá lớn");
      W(t.Tail, 8, (uint)tb ^ K1); W(t.Tail, 272, (uint)t.List.Count); g.Write(t.Tail, 0, TAIL);
      long end = g.Position; g.Position = 4; g.Write(BitConverter.GetBytes((uint)end), 0, 4); g.Flush(true); count = t.List.Count;
    }
    // Soát lại file vừa ghi: dữ liệu cũ còn nguyên, mọi file Việt hoá đúng nội dung, mục không đổi vẫn trỏ chỗ cũ
    using (var g = new FileStream(dst, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20)) {
      var n = Open(g); int dung = 0;
      if (n.List.Count != count || Body(g, start, null) != body) throw new Exception("ghép gói bị lỗi");
      for (int i = 0; i < count; i++) {
        E a = t.List[i], b = n.List[i]; P x; if (!Same(a.Raw, b.Raw)) throw new Exception("ghép sai mục: " + b.Name);
        if (!add.TryGetValue(b.Name, out x)) continue;
        if (b.Size != x.Size || !Same(Read(g, b.Off, b.Packed), x.Data)) throw new Exception("ghép sai file: " + b.Name);
        dung++;
      }
      if (dung < add.Count) throw new Exception("ghép thiếu file");
    }
    return doi;
  }
} }
'@
    }
    try { [void][Xb.Pck]::Merge($src, $dst, $parts) } catch { throw "Không ghép được $(Split-Path $src -Leaf): $(Get-Loi $_)" }
}
function Read-State {
    $script:root = "$Game\original-backup"
    if (Test-Path -LiteralPath "$Game\sao-luu-goc") { $script:root = "$Game\sao-luu-goc" }   # tên cũ, máy đã cài từ trước thì dùng tiếp
    $script:stateFile = "$root\installed.json"
    if (-not (Test-Path -LiteralPath $stateFile) -and (Test-Path -LiteralPath "$root\da-cai.json")) { $script:stateFile = "$root\da-cai.json" }   # tên cũ
    $script:state = @{}   # đường dẫn -> viet (mã băm bản đã cài), goc (mã băm bản sao lưu), luu (thư mục sao lưu)
    if (Test-Path -LiteralPath $stateFile) { (Read-Json $stateFile).files.PSObject.Properties | ForEach-Object { $state[$_.Name] = $_.Value } }
}
function Save-State {
    $o = [ordered]@{}; $state.Keys | Sort-Object | ForEach-Object { $o[$_] = $state[$_] }
    New-Item -ItemType Directory -Force $root | Out-Null
    [IO.File]::WriteAllText($stateFile, ([ordered]@{ files = $o } | ConvertTo-Json -Depth 5))
}

function Uninstall-Patch {
    Read-State
    if (-not $state.Count) { throw 'Chưa cài bản Việt hoá vào game này, không có gì để gỡ.' }
    Set-ServerNames -TraLai
    $skip = 0
    foreach ($rel in @($state.Keys | Sort-Object)) {
        $s = $state[$rel]; $dst = "$Game\$rel"; $bak = "$root\$($s.luu)\$rel"
        $cur = if (Test-Path -LiteralPath $dst) { Get-Sha $dst } else { '' }
        if ($cur -and $cur -ne $s.goc -and $cur -ne $s.viet) {
            Write-Host "  BỎ QUA $rel : game đã cập nhật file này sau khi cài, trả bản cũ về có thể làm hỏng game." -ForegroundColor Yellow
            $skip++; continue
        }
        if ($cur -ne $s.goc) {
            if (-not (Test-Path -LiteralPath $bak) -or (Get-Sha $bak) -ne $s.goc) {
                Write-Host "  BỎ QUA $rel : không có bản gốc để trả về (bộ game tải sẵn bản Việt thì không kèm bản gốc)." -ForegroundColor Yellow
                $skip++; continue
            }
            Copy-Checked $bak $dst $s.goc
        }
        $state.Remove($rel); Save-State
    }
    if ($skip) { throw "Còn $skip file chưa gỡ được. Dùng chức năng sửa/kiểm tra của launcher để lấy lại file gốc." }
    Write-Host "XONG, game đã về bản gốc. Bản sao lưu vẫn còn ở $root" -ForegroundColor Green
}

# rd không đi theo liên kết ra ngoài và xoá được cả file chỉ đọc
function Remove-Dir($d) {
    if (-not (Test-Path -LiteralPath $d)) { return }
    $env:XB_DEL = $d; & cmd.exe /d /c 'rd /s /q "%XB_DEL%"' 2>$null | Out-Null
    if (Test-Path -LiteralPath $d) { throw "Chưa xoá hết được $d. Đóng các cửa sổ đang mở thư mục đó rồi chạy lại." }
}
# Gỡ hết: cả game, bản Việt tải về, biểu tượng, thư mục ghi nhớ. Không đụng tới DirectX
function Remove-All {
    if ($Game) {
        Assert-NotRunning $Game; Read-State
        $up = Split-Path $Game
        $thieu = @($state.Keys | Where-Object { -not (Test-Path -LiteralPath "$root\$($state[$_].luu)\$_") }).Count
        $ve = $state.Count -and -not $thieu   # đủ bản sao lưu để về tiếng Trung; bộ game tải từ kho thì không kèm
        $ans = $env:XB_TRA_LOI
        if (-not $ans) {
            Add-Type -AssemblyName System.Windows.Forms
            $own = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
            $giu = if ($ve) { 'trả game về tiếng Trung' } else { 'giữ game như hiện tại' }
            $msg = "XOÁ HẲN cả thư mục game này?`n$Game`n`nYes: xoá hết, kể cả ảnh chụp và cài đặt trong đó (nhân vật nằm trên máy chủ nên không mất)`nNo: $giu, chỉ gỡ biểu tượng và phần tự cập nhật`nCancel: không làm gì"
            $ans = "$([Windows.Forms.MessageBox]::Show($own, $msg, $title, 'YesNoCancel', 'Warning', 'Button3'))"
        }
        if ($ans -notin 'Yes', 'No') { Write-Host 'Đã huỷ.'; return }
        if ($ans -eq 'Yes') {
            if (-not $up) { throw "Game nằm ngay gốc ổ đĩa $Game, không dám xoá cả ổ. Hãy tự xoá các thư mục của game." }
            Write-Host "Đang xoá $Game..."
            Remove-Dir $Game
        } elseif ($ve) { Write-Host 'Đang trả game về tiếng Trung...'; Uninstall-Patch }
        else { Write-Host "Giữ nguyên game ở $Game" }
        if (Test-Path -LiteralPath "$up\vietnamese-patch\manifest.json") { Remove-Dir "$up\vietnamese-patch" }
        if ((Split-Path $up -Leaf) -eq 'RedCliff' -and -not (Get-ChildItem -LiteralPath $up -Force)) { Remove-Item -LiteralPath $up }
    } else { Write-Host 'Không thấy game, chỉ dọn phần còn lại.' }
    $desk = if ($env:XB_DESKTOP) { $env:XB_DESKTOP } else { [Environment]::GetFolderPath('Desktop') }
    $lnk = 'RedCliff Vietnamese.lnk'
    if (Test-Path -LiteralPath "$desk\$lnk") {
        $s = (New-Object -ComObject Shell.Application).NameSpace($desk).ParseName($lnk).GetLink
        if ($s.Path -eq "$store\Run.cmd") { Remove-Item -LiteralPath "$desk\$lnk" }
    }
    Remove-Dir "$store\vietnamese-patch"
    foreach ($f in 'game.txt', 'run.ps1', 'run.ps1.new', 'Run.cmd.new') { Remove-Item -LiteralPath "$store\$f" -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $store) {
        Get-ChildItem -LiteralPath $store -Filter 'redcliff*.ico*' | Remove-Item -Force
        if ($env:XB_SELF -ne "$store\Run.cmd") { Remove-Item -LiteralPath "$store\Run.cmd" -Force -ErrorAction SilentlyContinue }   # đang chạy chính nó thì để lại
        if (-not (Get-ChildItem -LiteralPath $store -Force)) { Remove-Item -LiteralPath $store }
    }
    Write-Host 'Đã gỡ xong.' -ForegroundColor Green
}

# Tên cụm máy chủ trong launcher nằm ở cấu hình launcher tải về (UserData), không phải ở game_12.cfg đi kèm. File có 16 byte đầu
# (8 byte nhận dạng, u32 = 1, u32 độ dài), sau đó là XML UTF-8 bị thay từng byte theo một công thức cố định. Chỉ đổi chữ hiển thị
# (display), giữ khoá trong CDATA; chữ Việt được thêm dấu cách cho dài đúng bằng chữ Trung. Launcher tải lại thì lần mở sau sửa lại.
function Set-ServerNames([switch]$TraLai) {
    $f = "$Game\wmgplaunch\UserData\Config\game\zh_cn\12\game.cfg"
    if (-not (Test-Path -LiteralPath $f)) { return }
    try {
        [byte[]]$b = [IO.File]::ReadAllBytes($f)
        if ($b.Length -lt 17 -or [BitConverter]::ToString($b, 0, 12) -ne 'CA-9D-AE-86-BF-A9-A0-AA-01-00-00-00' -or [BitConverter]::ToInt32($b, 12) -ne $b.Length - 16) { return }
        $ma = New-Object byte[] 256; $giai = New-Object byte[] 256
        for ($i = 0; $i -lt 256; $i++) { $x = (0xA6 - ($i -bxor 1) + $(if ($i -band 16) { 32 } else { 0 })) -band 255; $ma[$i] = $x; $giai[$x] = $i }
        $n = $b.Length - 16; $d = New-Object byte[] $n
        for ($i = 0; $i -lt $n; $i++) { $d[$i] = $giai[$b[$i + 16]] }
        $u = New-Object Text.UTF8Encoding $false, $true
        $goc = $u.GetString($d); $t = $goc
        $ten = [ordered]@{ '电信线路' = 'Telecom'; '网通线路' = 'Netcom'; '自动选择' = 'Tự chọn' }
        $so = '一二三四五六七八九'
        for ($i = 0; $i -lt 9; $i++) { $ten["双线$($so[$i])区"] = "Máy chủ $($i + 1)" }
        foreach ($k in $ten.Keys) {
            $v = $ten[$k] + ' ' * ($u.GetByteCount($k) - $u.GetByteCount($ten[$k]))
            $t = if ($TraLai) { $t.Replace("display=`"$v`"", "display=`"$k`"") } else { $t.Replace("display=`"$k`"", "display=`"$v`"") }
        }
        if ($t -ceq $goc) { return }
        $d = $u.GetBytes($t)
        if ($d.Length -ne $n) { return }
        for ($i = 0; $i -lt $n; $i++) { $b[$i + 16] = $ma[$d[$i]] }
        [IO.File]::WriteAllBytes("$f.tmp", $b); Move-Item -LiteralPath "$f.tmp" -Destination $f -Force
    } catch { Write-Host "  Không đổi được tên máy chủ trong launcher: $($_.Exception.Message)" -ForegroundColor Yellow }
}

# -ChiLauncher: chỉ chép file trong wmgplaunch, dùng khi game khác phiên bản với bản Việt
function Install-Patch($here, [switch]$ChiLauncher) {
    Read-State
    # Launcher ghi cụm máy chủ (tên chữ Trung) vào currentserver.ini bằng hàm Unicode của Windows. File kiểu ANSI trên máy
    # không dùng bảng mã 936 thì thành "????" và game không tìm ra máy chủ; file UTF-16 có BOM thì ghi/đọc đúng.
    $ini = "$Game\element\userdata\currentserver.ini"
    [byte[]]$b = @(); if (Test-Path -LiteralPath $ini) { $b = [IO.File]::ReadAllBytes($ini) }
    if (-not ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE)) {
        $t = [Text.Encoding]::GetEncoding(936).GetString($b) -replace '(?m)^(CurrentGroup=)\?+(?=\r?$)', ('$1' + '双线九区')
        if ($t -notmatch 'CurrentGroup=') { $t = "[Server]`r`nCurrentGroup=双线九区`r`n" }
        New-Item -ItemType Directory -Force (Split-Path $ini) | Out-Null
        [IO.File]::WriteAllText($ini, $t, [Text.Encoding]::Unicode)
    }
    Set-ServerNames
    $version = Get-GameVersion $Game
    $m = Read-Json "$here\manifest.json"
    if (-not $ChiLauncher -and "$($m.version)" -ne $version) { throw "Bản Việt hoá $($m.viet) làm cho game $($m.version), game đang là $version. Chờ bản Việt hoá mới, hoặc cập nhật game trong launcher, rồi chạy lại." }
    if (-not $ChiLauncher) { Write-Host "Kiểm tra bản Việt hoá $($m.viet) trong game..." }
    $todo = @()
    $ds = @($m.files.PSObject.Properties); if ($m.merge) { $ds += @($m.merge.PSObject.Properties) }   # merge: gói chỉ tải phần Việt hoá rồi ghép
    foreach ($p in $ds) {
        $rel = $p.Name
        if ($ChiLauncher -and $rel -notlike 'wmgplaunch\*') { continue }
        $src = "$here\$rel"; $dst = "$Game\$rel"
        $ghep = $p.Value.parts; $goi = if ($ghep) { $ghep.sha256 -join ',' } else { $null }
        foreach ($f in $(if ($ghep) { $ghep } else { [pscustomobject]@{ path = $rel; sha256 = $p.Value.viet } })) {
            if (-not (Test-Path -LiteralPath "$here\$($f.path)") -or (Get-Sha "$here\$($f.path)") -ne $f.sha256) {
                if (-not $dev) { Remove-Item -LiteralPath "$here\$($f.path)" -ErrorAction SilentlyContinue }   # Update-Patch thấy thiếu thì tải lại
                throw "File Việt hoá thiếu hoặc hỏng: $($f.path)"
            }
        }
        if (-not (Test-Path -LiteralPath $dst)) { throw "Game thiếu file: $rel" }
        $cur = Get-Sha $dst
        if ($cur -eq $p.Value.viet -or ($goi -and $state.ContainsKey($rel) -and $state[$rel].viet -eq $cur -and $state[$rel].goi -eq $goi)) { continue }
        $ours = $state.ContainsKey($rel) -and $state[$rel].viet -eq $cur -and ($state[$rel].goc -eq $p.Value.goc -or $state[$rel].luu -eq $version)
        # Gói vừa được patcher cập nhật, còn lẫn file Việt cũ: sao lưu bản gốc sạch kèm theo, không sao lưu bản lẫn
        $clean = if ($p.Value.lan -and $cur -eq $p.Value.lan) { "$here\clean-original\$rel" } else { $null }
        # Máy người chơi (không kèm clean-original): patcher mỗi máy ghi gói .pck một kiểu nên bản gốc ở đó khác mã băm,
        # đúng phiên bản là cài được. File lạ thì sao lưu như bản gốc; file do script này cài rồi bị patcher sửa thì không đáng sao lưu
        $portable = -not (Test-Path -LiteralPath "$here\clean-original")
        $noBackup = $portable -and ($clean -or ($state.ContainsKey($rel) -and -not $ours -and $cur -ne $p.Value.goc -and $cur -ne $state[$rel].goc))
        if ($noBackup) { $clean = $null }
        if (-not $ours -and -not $clean -and -not $portable -and $cur -ne $p.Value.goc -and -not $BoQuaKiemTra) {
            throw "$rel trong game không phải bản gốc $version, cũng không phải bản do script này cài. Chưa đụng gì vào game. Nếu chắc chắn muốn ghi đè: thêm -BoQuaKiemTra (vẫn sao lưu file hiện tại)."
        }
        $todo += [pscustomobject]@{ rel = $rel; src = $src; dst = $dst; cur = $cur; ours = $ours; noBackup = $noBackup; clean = $clean; goc = $p.Value.goc; viet = $p.Value.viet; ghep = $ghep; goi = $goi; size = $(if ($ghep) { (Get-Item -LiteralPath $dst).Length + ($ghep | ForEach-Object { (Get-Item -LiteralPath "$here\$($_.path)").Length } | Measure-Object -Sum).Sum } else { (Get-Item -LiteralPath $src).Length }) }
    }
    if (-not $todo) { if (-not $ChiLauncher) { Write-Host '  đã đủ, không phải cài lại' -ForegroundColor Green }; return }

    $need = 2 * ($todo | Measure-Object size -Sum).Sum + 100MB
    $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Game))).AvailableFreeSpace
    if ($free -lt $need) { throw "Ổ đĩa còn thiếu chỗ: cần khoảng $([math]::Ceiling($need / 1MB)) MB." }

    # Sao lưu hết xong mới bắt đầu ghi đè
    Write-Host "  đang cài $($todo.Count) file..."
    foreach ($t in $todo) {
        if ($t.ours -or $t.noBackup) { continue }
        if ($t.clean) { $t.cur = $t.goc } else { $t.clean = $t.dst }
        $bak = "$root\$version\$($t.rel)"
        if (-not (Test-Path -LiteralPath $bak) -or (Get-Sha $bak) -ne $t.cur) {
            if (Test-Path -LiteralPath $bak) { Move-Item -LiteralPath $bak -Destination "$bak.cu-$(Get-Date -Format yyyyMMddHHmmss)" }
            Copy-Checked $t.clean $bak $t.cur
        }
    }
    foreach ($t in $todo) {
        $keep = $t.ours -or ($t.noBackup -and $state.ContainsKey($t.rel) -and $state[$t.rel].luu -eq $version)   # bản sao lưu cũ vẫn dùng được
        $goc = if ($keep) { $state[$t.rel].goc } elseif ($t.noBackup) { $t.goc } else { $t.cur }
        $luu = if ($keep) { $state[$t.rel].luu } else { $version }
        if ($t.ghep) {
            # File trong game do script này cài và còn bản gốc thì ghép từ bản gốc: kết quả sạch như cài lần đầu. Không thì ghép vào file đang có
            $s = $state[$t.rel]; $bak = if ($s) { "$root\$($s.luu)\$($t.rel)" } else { '' }
            $con = $bak -and (Test-Path -LiteralPath $bak) -and (Get-Sha $bak) -eq $s.goc
            $nen = if ($con -and (Get-Sha $t.dst) -eq $s.viet) { $bak } else { $t.dst }
            $tmp = "$($t.dst).xbghep"; $xbp = @($t.ghep | ForEach-Object { "$here\$($_.path)" })
            try {
                try { Merge-Pck $nen $tmp $xbp }
                catch {   # file trong game hỏng mà bản gốc đúng phiên bản vẫn còn: ghép từ bản gốc
                    if (-not $con -or $nen -eq $bak -or $s.luu -ne $version) { throw }
                    Write-Host "  $(Get-Loi $_), dùng bản sao lưu..." -ForegroundColor Yellow
                    Merge-Pck $bak $tmp $xbp
                }
                $t.viet = Get-Sha $tmp   # mỗi máy một khác vì gói gốc mỗi máy một khác
                Move-Item -LiteralPath $tmp -Destination $t.dst -Force
            } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
        } else { Copy-Checked $t.src $t.dst $t.viet }
        $state[$t.rel] = [pscustomobject]@{ viet = $t.viet; goc = $goc; luu = $luu; goi = $t.goi }
        Save-State
    }
    Write-Host "  đã cài xong. Bản gốc lưu ở $root" -ForegroundColor Green
}

# Biểu tượng ngoài màn hình, trỏ vào một bản Run.cmd giữ trong $store
function New-Shortcut {
    if (-not $env:XB_SELF) { return }
    try {
        $me = "$store\Run.cmd"
        if ($env:XB_SELF -ne $me) { Copy-Item -LiteralPath $env:XB_SELF -Destination $me -Force }
        $desk = if ($env:XB_DESKTOP) { $env:XB_DESKTOP } else { [Environment]::GetFolderPath('Desktop') }
        $lnk = 'RedCliff Vietnamese.lnk'
        $ico = "$store\redcliff-3.ico"
        if (-not (Test-Path -LiteralPath $ico)) {
            try {
                $r = Open-Url 'main/patch/redcliff-3.ico'; $in = $r.GetResponseStream(); $out = [IO.File]::Create("$ico.tmp")
                try { $in.CopyTo($out) } finally { $out.Close(); $in.Close(); $r.Close() }
                Move-Item -LiteralPath "$ico.tmp" -Destination $ico -Force
            } catch { $ico = "$Game\element\elementclient.exe" }   # không tải được thì dùng tạm hình của game
        }
        $co = Test-Path -LiteralPath "$desk\$lnk"
        if ($co) {
            $s = (New-Object -ComObject Shell.Application).NameSpace($desk).ParseName($lnk).GetLink; $cu = ''; [void]$s.GetIconLocation([ref]$cu)
            if ($cu -eq $ico -or $ico -notlike '*.ico') { return }
            $s.SetIconLocation($ico, 0); $s.Save(); return
        }
        # WScript.Shell làm hỏng chữ Trung trong đường dẫn: chỉ dùng nó tạo file, rồi đặt đường dẫn bằng Shell.Application
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut("$desk\$lnk"); $s.TargetPath = "$env:SystemRoot\System32\cmd.exe"; $s.Save()
        $s = (New-Object -ComObject Shell.Application).NameSpace($desk).ParseName($lnk).GetLink
        $s.Path = $me; $s.Arguments = ''; $s.WorkingDirectory = $store; $s.SetIconLocation($ico, 0); $s.Save()
        Write-Host 'Lần sau chơi bằng biểu tượng "RedCliff Vietnamese" ngoài màn hình.' -ForegroundColor Green
    } catch { Write-Host "  Không tạo được biểu tượng: $(Get-Loi $_). Lần sau cứ chạy Run.cmd." -ForegroundColor Yellow }
}

# elementclient.exe cần d3dx9_43.dll 64-bit, Windows không có sẵn. Bộ cài của Microsoft đi kèm trong game
function Install-DirectX {
    $sys = "$env:SystemRoot\$(if ([Environment]::Is64BitProcess) { 'System32' } else { 'Sysnative' })"
    if (Test-Path -LiteralPath "$sys\d3dx9_43.dll") { return }
    $setup = "$Game\element\directx\dxsetup.exe"
    Write-Host 'Máy thiếu DirectX 9, đang cài. Windows hỏi quyền thì bấm Yes...'
    try { Start-Process -FilePath $setup -ArgumentList '/silent' -Verb RunAs -Wait } catch {}
    if (Test-Path -LiteralPath "$sys\d3dx9_43.dll") { Write-Host '  đã cài xong DirectX.' -ForegroundColor Green }
    else { Write-Host "  Chưa cài được DirectX, bấm Bắt đầu sẽ báo thiếu d3dx9_43.dll. Hãy tự chạy file: $setup" -ForegroundColor Yellow }
}

# WmgpLauncher.exe tải lại bản tiếng Trung nên mở thẳng wmgl.exe. Phải có quyền admin: thiếu thì bấm Bắt đầu không mở được
# game (launcher tạo vùng nhớ Global\ArcGame_ShareMem)
function Start-Game {
    Write-Host 'Đang mở game... Windows hỏi quyền thì bấm Yes.'
    Start-Process -FilePath "$Game\wmgplaunch\wmgl.exe" -WorkingDirectory "$Game\wmgplaunch" -ArgumentList '/launcher --startfromgame --gameid:12 --lang:100' -Verb RunAs
}

try {
    if ($Uninstall -and -not $dev) {
        if (-not $Game) { $Game = Find-Game } elseif (-not (Test-Game $Game)) { throw "Không thấy game trong: $Game" }
        if ($Game) { $Game = (Resolve-Path -LiteralPath $Game).ProviderPath.TrimEnd('\'); Write-Host "Game: $Game" }
        Remove-All; exit 0
    }
    if ($Game) { if (-not (Test-Game $Game)) { throw "Không thấy game trong: $Game" } }
    else { $Game = Select-Game; if (-not $Game) { Write-Host 'Đã huỷ.'; exit 0 } }
    $Game = (Resolve-Path -LiteralPath $Game).ProviderPath.TrimEnd('\')
    if (-not $dev) { New-Item -ItemType Directory -Force $store | Out-Null; [IO.File]::WriteAllText("$store\game.txt", "$Game`r`n", $utf8) }
    Write-Host "Game: $Game (phiên bản $(Get-GameVersion $Game))"
    Assert-NotRunning $Game
    if ($Uninstall) { Uninstall-Patch; exit 0 }

    $patch = $PSScriptRoot
    if (-not $dev) {
        $patch = Get-PatchDir $Game
        Update-Patch $patch
        if (-not (Test-Path -LiteralPath "$patch\manifest.json")) { throw 'Chưa tải được bản Việt hoá. Kiểm tra mạng rồi chạy lại.' }
        # script của cách cài cũ, giờ đã gộp vào file này
        foreach ($f in 'install.ps1', 'install.bat', 'uninstall.bat', 'play.bat', 'find-game.ps1', 'update.ps1', 'update.json', 'game.txt') { Remove-Item -LiteralPath "$patch\$f" -ErrorAction SilentlyContinue }
        New-Shortcut
        # Gói trước đây tải nguyên, giờ chỉ tải phần để ghép: bỏ bản cũ cho đỡ tốn ổ đĩa
        $ghep = (Read-Json "$patch\manifest.json").merge
        if ($ghep) {
            foreach ($p in $ghep.PSObject.Properties) { Remove-Item -LiteralPath "$patch\$($p.Name)" -Force -ErrorAction SilentlyContinue }
            $dung = @($ghep.PSObject.Properties | ForEach-Object { $_.Value.parts.path })
            Get-ChildItem -LiteralPath "$patch\merge" -ErrorAction SilentlyContinue | Where-Object { "merge\$($_.Name)" -notin $dung } | Remove-Item -Force
        }
    }
    $loi = $false
    try {
        try { Install-Patch $patch }
        catch {
            if ($dev -or $_.Exception.Message -notlike 'File Việt hoá thiếu hoặc hỏng*') { throw }
            Write-Host "  $(Get-Loi $_)" -ForegroundColor Yellow
            Update-Patch $patch; Install-Patch $patch
        }
    } catch {
        $loi = $true
        Write-Host "Chưa cài được bản Việt hoá: $(Get-Loi $_)" -ForegroundColor Yellow
        if ($_.Exception -is [UnauthorizedAccessException]) { Write-Host 'Không có quyền ghi: bấm chuột phải vào Run.cmd, chọn Run as administrator.' }
        if ($NoPlay) { exit 1 }
        Install-Patch $patch -ChiLauncher
        Write-Host 'Vẫn mở game, có thể còn chỗ tiếng Trung.' -ForegroundColor Yellow
    }
    if ($NoPlay) { exit 0 }
    if ($loi) { Read-Host 'Bấm Enter để mở game' | Out-Null }
    Install-DirectX
    Start-Game
    exit 0
} catch {
    Write-Host "DỪNG: $(Get-Loi $_)" -ForegroundColor Red
    exit 1
}
