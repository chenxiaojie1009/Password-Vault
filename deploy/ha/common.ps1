# ============================================================
#  设备管理器 · 双机互备公共函数库
#  由 ha-agent.ps1 / failback.ps1 引用，不单独运行。
#  目标环境：Windows PowerShell 5.1
# ============================================================

function Get-HaConfig {
    $file = Join-Path $PSScriptRoot 'ha-config.ps1'
    if (-not (Test-Path $file)) { throw "找不到配置文件：$file" }
    return (& $file)
}

function Initialize-HaEnv {
    param($Cfg)
    $dirs = @(
        $Cfg.HaDir,
        (Join-Path $Cfg.HaDir 'logs'),
        (Join-Path $Cfg.HaDir 'share'),
        (Join-Path $Cfg.HaDir 'share\backups'),
        (Join-Path $Cfg.HaDir 'pre-swap')
    )
    foreach ($d in $dirs) {
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    }
}

function Write-HaLog {
    param([string]$Message, [string]$Level = 'INFO', $Cfg)
    $line = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + " [$Level] $Message"
    Write-Host $line
    try {
        $logDir = Join-Path $Cfg.HaDir 'logs'
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
        $file = Join-Path $logDir ('ha-' + (Get-Date -Format 'yyyyMMdd') + '.log')
        Add-Content -Path $file -Value $line -Encoding UTF8
        Get-ChildItem $logDir -Filter 'ha-*.log' -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-14) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    } catch { }
}

# ---------------- 浮动地址 ----------------

function Convert-PrefixToMask {
    param([int]$Prefix)
    $bits = ('1' * $Prefix).PadRight(32, '0')
    $parts = @()
    for ($i = 0; $i -lt 4; $i++) { $parts += [Convert]::ToInt32($bits.Substring($i * 8, 8), 2) }
    return ($parts -join '.')
}

function Test-VipHeld {
    param($Cfg)
    try {
        return [bool](Get-NetIPAddress -IPAddress $Cfg.Vip -ErrorAction Stop)
    } catch { }
    $out = (& netsh interface ipv4 show addresses) | Out-String
    return ($out -match [regex]::Escape($Cfg.Vip))
}

function Add-HaVip {
    param($Cfg)
    $ifArg = 'name="' + $Cfg.InterfaceAlias + '"'
    $mask = Convert-PrefixToMask $Cfg.VipPrefixLength
    & netsh interface ipv4 add address $ifArg $Cfg.Vip $mask | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "添加浮动地址失败，netsh 退出码 $LASTEXITCODE" }
}

function Remove-HaVip {
    param($Cfg)
    $ifArg = 'name="' + $Cfg.InterfaceAlias + '"'
    & netsh interface ipv4 delete address $ifArg $Cfg.Vip | Out-Null
}

# ---------------- 程序进程 ----------------

function Test-AppRunning {
    param($Cfg)
    return [bool](Get-Process -Name $Cfg.ProcessName -ErrorAction SilentlyContinue)
}

function Start-HaApp {
    param($Cfg)
    if (Test-AppRunning $Cfg) { return }
    $exe = Join-Path $Cfg.AppDir $Cfg.ExeName
    if (-not (Test-Path $exe)) { throw "找不到程序文件：$exe" }
    Start-Process -FilePath $exe -WorkingDirectory $Cfg.AppDir -WindowStyle Hidden
}

function Stop-HaApp {
    param($Cfg)
    Get-Process -Name $Cfg.ProcessName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $n = 0
    while ((Test-AppRunning $Cfg) -and $n -lt 40) { Start-Sleep -Milliseconds 500; $n++ }
}

# 回切准备期间暂停“程序自动拉起”，否则代理会把刚换完数据的程序重新拉起
function Test-AppHold {
    param($Cfg)
    return (Test-Path (Join-Path $Cfg.HaDir 'hold-app.flag'))
}

function Set-AppHold {
    param($Cfg)
    New-Item -ItemType File -Force -Path (Join-Path $Cfg.HaDir 'hold-app.flag') | Out-Null
}

function Clear-AppHold {
    param($Cfg)
    Remove-Item (Join-Path $Cfg.HaDir 'hold-app.flag') -Force -ErrorAction SilentlyContinue
}

# ---------------- 网络探测 ----------------

function Test-Icmp {
    param([string]$Target, [int]$TimeoutMs = 1000)
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $reply = $ping.Send($Target, $TimeoutMs)
        return ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
    } catch { return $false }
}

function Test-TcpPort {
    param([string]$Target, [int]$Port, [int]$TimeoutMs = 800)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($Target, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) { return $false }
        $client.EndConnect($iar)
        return $true
    } catch { return $false } finally { $client.Close() }
}

# 对端是否已经占着浮动地址：ICMP 或业务端口任一有响应即视为有人持有
function Test-VipTaken {
    param($Cfg)
    if (Test-Icmp $Cfg.Vip 800) { return $true }
    return (Test-TcpPort $Cfg.Vip $Cfg.Port 800)
}

# ---------------- 凭据（DPAPI 机器级加密） ----------------

function Protect-HaText {
    param([string]$Plain)
    Add-Type -AssemblyName System.Security -ErrorAction SilentlyContinue
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Plain)
    $enc = [System.Security.Cryptography.ProtectedData]::Protect(
        $bytes, $null, [System.Security.Cryptography.DataProtectionScope]::LocalMachine)
    return [Convert]::ToBase64String($enc)
}

function Unprotect-HaText {
    param([string]$B64)
    Add-Type -AssemblyName System.Security -ErrorAction SilentlyContinue
    $enc = [Convert]::FromBase64String($B64)
    $bytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
        $enc, $null, [System.Security.Cryptography.DataProtectionScope]::LocalMachine)
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

function Save-HaSecret {
    param([string]$Name, [hashtable]$Data, $Cfg)
    $path = Join-Path $Cfg.HaDir "$Name.cred"
    $b64 = Protect-HaText ($Data | ConvertTo-Json -Compress)
    [System.IO.File]::WriteAllText($path, $b64, [System.Text.Encoding]::ASCII)
    # 只留 SYSTEM、管理员组和执行本脚本的账号；用 SID 指定，不受系统语言影响
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    & icacls $path /inheritance:r /grant '*S-1-5-18:F' '*S-1-5-32-544:F' | Out-Null
    & icacls $path /grant "${me}:F" | Out-Null
}

function Read-HaSecret {
    param([string]$Name, $Cfg)
    $path = Join-Path $Cfg.HaDir "$Name.cred"
    if (-not (Test-Path $path)) { throw "缺少凭据文件 $path，请先运行 install-ha.ps1" }
    return (Unprotect-HaText ([System.IO.File]::ReadAllText($path)) | ConvertFrom-Json)
}

# ---------------- 应用 API（仅走本机回环明文） ----------------

function Get-HaToken {
    param($Cfg, [switch]$Force)
    $tokenFile = Join-Path $Cfg.HaDir 'token.json'
    if (-not $Force -and (Test-Path $tokenFile)) {
        try {
            $cached = Get-Content $tokenFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cached.expires_at -and ([datetime]$cached.expires_at) -gt (Get-Date).AddMinutes(15)) {
                return $cached.token
            }
        } catch { }
    }
    $cred = Read-HaSecret 'sync' $Cfg
    $body = @{ username = $cred.user; password = $cred.password } | ConvertTo-Json
    $resp = Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/auth/login" -Method Post `
        -ContentType 'application/json' -Body $body -TimeoutSec 60
    @{ token = $resp.access_token; expires_at = (Get-Date).AddMinutes(465).ToString('o') } |
        ConvertTo-Json | Set-Content -Path $tokenFile -Encoding UTF8
    return $resp.access_token
}

function Invoke-HaApi {
    param($Cfg, [string]$Uri, [string]$Method = 'Get', [int]$TimeoutSec = 600)
    $token = Get-HaToken $Cfg
    try {
        return Invoke-RestMethod -Uri $Uri -Method $Method -TimeoutSec $TimeoutSec `
            -Headers @{ Authorization = "Bearer $token" }
    } catch {
        $status = 0
        try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        if ($status -eq 401) {
            $token = Get-HaToken $Cfg -Force
            return Invoke-RestMethod -Uri $Uri -Method $Method -TimeoutSec $TimeoutSec `
                -Headers @{ Authorization = "Bearer $token" }
        }
        throw
    }
}

# ---------------- 对端共享 ----------------

function Connect-HaPeerShare {
    param($Cfg)
    $share = "\\$($Cfg.PeerIp)\$($Cfg.ShareName)"
    if (Test-Path (Join-Path $share 'backups')) { return $share }
    try {
        $cred = Read-HaSecret 'transport' $Cfg
        New-SmbMapping -RemotePath $share -UserName "$($Cfg.PeerIp)\$($cred.user)" `
            -Password $cred.password -Persistent $false -ErrorAction Stop | Out-Null
    } catch {
        Write-HaLog "挂载对端共享失败：$($_.Exception.Message)" 'WARN' $Cfg
    }
    if (Test-Path (Join-Path $share 'backups')) { return $share }
    return $null
}

# ---------------- 快照发布（持有浮动地址的一方执行） ----------------

function Invoke-HaSnapshotPublish {
    param($Cfg)
    if (-not (Test-VipHeld $Cfg)) { return }

    # 让应用自己做一次在线备份：内部用 SQLite 在线备份 API，写入过程中取快照也安全
    Invoke-HaApi $Cfg -Uri "http://127.0.0.1:$($Cfg.Port)/api/backups" -Method Post | Out-Null

    $appBackups = Join-Path $Cfg.AppDir 'backups'
    $newest = Get-ChildItem $appBackups -Filter 'backup_*.db' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $newest) { Write-HaLog '应用未生成备份文件，跳过发布' 'WARN' $Cfg; return }

    $ts = $newest.BaseName -replace '^backup_', ''
    $dest = Join-Path $Cfg.HaDir 'share\backups'
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $marker = Join-Path $dest "snapshot_$ts.ready"
    if (Test-Path $marker) { return }

    Copy-Item $newest.FullName (Join-Path $dest "backup_$ts.db") -Force
    $zip = Join-Path $appBackups "uploads_$ts.zip"
    if (Test-Path $zip) {
        Copy-Item $zip (Join-Path $dest "uploads_$ts.zip") -Force
    } else {
        # 附件目录为空时应用不会打 zip，用 .none 标记让备机清空自己的附件目录
        New-Item -ItemType File -Force -Path (Join-Path $dest "uploads_$ts.none") | Out-Null
    }
    New-Item -ItemType File -Force -Path $marker | Out-Null
    Write-HaLog "已发布快照 $ts 到共享目录" 'INFO' $Cfg

    # 只保留最近 KeepShareSnapshots 份
    Get-ChildItem $dest -Filter 'snapshot_*.ready' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -Skip $Cfg.KeepShareSnapshots | ForEach-Object {
            $t = $_.BaseName -replace '^snapshot_', ''
            foreach ($suffix in @("backup_$t.db", "uploads_$t.zip", "uploads_$t.none")) {
                Remove-Item (Join-Path $dest $suffix) -Force -ErrorAction SilentlyContinue
            }
            Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
        }
}

# ---------------- 数据跟随（未持有浮动地址的一方执行） ----------------

function Apply-HaSnapshot {
    param($Cfg, [string]$Ts, [string]$DbPath, [string]$ZipPath, [string]$NonePath, [switch]$NoStart)

    Write-HaLog "开始应用快照 $Ts" 'INFO' $Cfg
    Stop-HaApp $Cfg

    $cur = Join-Path $Cfg.AppDir 'device_manager.db'
    if (Test-Path $cur) {
        $keep = Join-Path $Cfg.HaDir 'pre-swap'
        Copy-Item $cur (Join-Path $keep "device_manager_$Ts.bak") -Force
        Get-ChildItem $keep -Filter '*.bak' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    Copy-Item $DbPath $cur -Force

    $uploadDir = Join-Path $Cfg.AppDir 'uploads'
    if (Test-Path $ZipPath) {
        if (-not (Test-Path $uploadDir)) { New-Item -ItemType Directory -Force -Path $uploadDir | Out-Null }
        Remove-Item (Join-Path $uploadDir '*') -Recurse -Force -ErrorAction SilentlyContinue
        Expand-Archive -Path $ZipPath -DestinationPath $uploadDir -Force
    } elseif (Test-Path $NonePath) {
        if (-not (Test-Path $uploadDir)) { New-Item -ItemType Directory -Force -Path $uploadDir | Out-Null }
        Remove-Item (Join-Path $uploadDir '*') -Recurse -Force -ErrorAction SilentlyContinue
    }

    if (-not $NoStart -and -not (Test-AppHold $Cfg)) {
        Start-HaApp $Cfg
        Start-Sleep -Seconds 2
        if (Test-AppRunning $Cfg) { Write-HaLog "快照 $Ts 应用完成，程序已启动" 'INFO' $Cfg }
        else { Write-HaLog "快照 $Ts 已应用，但程序未能启动" 'ERROR' $Cfg }
    } else {
        Write-HaLog "快照 $Ts 已应用，程序保持停止（等待接管）" 'INFO' $Cfg
    }
}

function Invoke-HaFollowSync {
    param($Cfg)
    if (Test-VipHeld $Cfg) { return }

    $share = Connect-HaPeerShare $Cfg
    if (-not $share) { Write-HaLog '对端共享不可达，本次跳过同步' 'WARN' $Cfg; return }

    $snapDir = Join-Path $share 'backups'
    $stateFile = Join-Path $Cfg.HaDir 'last-applied.txt'
    $last = ''
    if (Test-Path $stateFile) { $last = (Get-Content $stateFile -Raw).Trim() }

    $ready = Get-ChildItem $snapDir -Filter 'snapshot_*.ready' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending
    foreach ($marker in $ready) {
        $ts = $marker.BaseName -replace '^snapshot_', ''
        if ($ts -le $last) { break }
        $dbPath = Join-Path $snapDir "backup_$ts.db"
        if (-not (Test-Path $dbPath)) { continue }
        Apply-HaSnapshot $Cfg -Ts $ts -DbPath $dbPath `
            -ZipPath (Join-Path $snapDir "uploads_$ts.zip") `
            -NonePath (Join-Path $snapDir "uploads_$ts.none")
        Set-Content -Path $stateFile -Value $ts -Encoding ASCII
        return
    }
}
