# ============================================================
#  设备管理器 · 双机互备安装脚本
#  两台服务器各执行一次（先 A 后 B），必须在管理员 PowerShell 下运行。
#
#  用法示例：
#    .\install-ha.ps1
#    .\install-ha.ps1 -SecretKeyFile D:\secret.key -TlsCertFile D:\server.crt -TlsKeyFile D:\server.key
#
#  交互中需要输入三项密码，两台服务器必须一致：
#    1) 传输账号 dmha 的密码        —— 用于备机读取主机共享
#    2) 应用同步账号 ha-sync 的密码 —— 用于主机调用本机回环接口生成快照
#    3) 现有应用管理员账号的密码    —— 仅用于在本机创建 ha-sync
# ============================================================
#requires -Version 5.1

[CmdletBinding()]
param(
    [string]$TransportPassword,
    [string]$SyncUser = 'ha-sync',
    [string]$SyncPassword,
    [string]$AdminUser,
    [string]$AdminPassword,
    [string]$SecretKeyFile,
    [string]$TlsCertFile,
    [string]$TlsKeyFile,
    [switch]$SkipFirewall
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

$Cfg = Get-HaConfig
Initialize-HaEnv $Cfg

function Assert-Administrator {
    $principal = New-Object Security.Principal.WindowsPrincipal(
        [Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw '请以管理员身份运行本脚本。'
    }
}

function Read-PlainPassword {
    param([string]$Prompt)
    $sec = Read-Host -Prompt $Prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function New-RandomKeyText {
    $bytes = New-Object byte[] 36
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    return ([Convert]::ToBase64String($bytes) -replace '\+', '-' -replace '/', '_' -replace '=', '')
}

function Wait-HaApp {
    param($Cfg, [int]$TimeoutSeconds = 60)
    for ($i = 0; $i -lt $TimeoutSeconds; $i++) {
        if (Test-TcpPort '127.0.0.1' $Cfg.Port 800) { return $true }
        Start-Sleep -Seconds 1
    }
    return $false
}

function New-FirewallRuleIfMissing {
    param([string]$DisplayName, [hashtable]$Params)
    if (Get-NetFirewallRule -DisplayName $DisplayName -ErrorAction SilentlyContinue) { return }
    New-NetFirewallRule -DisplayName $DisplayName -Action Allow -Enabled True @Params | Out-Null
    Write-Host "  已放行：$DisplayName"
}

# ============================================================
Assert-Administrator

Write-Host ''
Write-Host '===== 设备管理器双机互备 · 安装 =====' -ForegroundColor Cyan
Write-Host ("本机角色 : {0}" -f $Cfg.Role)
Write-Host ("本机 IP  : {0}      对端 IP : {1}" -f $Cfg.NodeIp, $Cfg.PeerIp)
Write-Host ("浮动地址 : {0}      端口    : {1}" -f $Cfg.Vip, $Cfg.Port)
Write-Host ("程序目录 : {0}" -f $Cfg.AppDir)
Write-Host ("工作目录 : {0}" -f $Cfg.HaDir)
Write-Host ''

if (-not (Test-Path (Join-Path $Cfg.AppDir $Cfg.ExeName))) {
    throw "程序目录里找不到 $($Cfg.ExeName)：$($Cfg.AppDir)。请先修改 ha-config.ps1 里的 AppDir。"
}
if ($Cfg.Role -ne 'master' -and $Cfg.Role -ne 'backup') {
    throw "ha-config.ps1 里的 Role 只能是 master 或 backup，当前是 '$($Cfg.Role)'。"
}

# ---- 1. 加密密钥 ---------------------------------------------------------
Write-Host '[1/8] 检查加密密钥 secret.key' -ForegroundColor Cyan
$secretPath = Join-Path $Cfg.AppDir 'secret.key'
if ($SecretKeyFile) {
    Copy-Item $SecretKeyFile $secretPath -Force
    Write-Host "  已从 $SecretKeyFile 导入密钥"
} elseif (-not (Test-Path $secretPath)) {
    [System.IO.File]::WriteAllText($secretPath, (New-RandomKeyText) + "`n",
        (New-Object System.Text.UTF8Encoding($false)))
    Write-Host '  已生成新的随机密钥' -ForegroundColor Yellow
} else {
    Write-Host '  使用程序目录下已有的 secret.key'
}
& icacls $secretPath /inheritance:r /grant '*S-1-5-18:F' '*S-1-5-32-544:F' | Out-Null
$secretHash = (Get-FileHash $secretPath -Algorithm SHA256).Hash
Write-Host ("  secret.key SHA256 = {0}" -f $secretHash) -ForegroundColor Green
Write-Host '  >> 两台必须完全相同：请在另一台上核对这个哈希值' -ForegroundColor Yellow

# ---- 2. TLS 证书 ---------------------------------------------------------
Write-Host '[2/8] 配置双机共享 TLS 证书' -ForegroundColor Cyan
$tlsDir = Join-Path $Cfg.HaDir 'tls'
New-Item -ItemType Directory -Force -Path $tlsDir | Out-Null
$certPath = Join-Path $tlsDir 'server.crt'
$keyPath = Join-Path $tlsDir 'server.key'
if ($TlsCertFile -and $TlsKeyFile) {
    Copy-Item $TlsCertFile $certPath -Force
    Copy-Item $TlsKeyFile $keyPath -Force
    Write-Host '  已导入指定证书'
}
if ((Test-Path $certPath) -and (Test-Path $keyPath)) {
    [Environment]::SetEnvironmentVariable('DM_TLS_CERT_FILE', $certPath, 'Machine')
    [Environment]::SetEnvironmentVariable('DM_TLS_KEY_FILE', $keyPath, 'Machine')
    Write-Host "  已设置机器级环境变量 DM_TLS_CERT_FILE / DM_TLS_KEY_FILE"
    if (Test-AppRunning $Cfg) {
        # 机器级环境变量对已经启动的进程不生效，必须重启程序才会载入新证书
        Write-Host '  程序正在运行，重启以载入证书配置...'
        Stop-HaApp $Cfg
    }
} else {
    Write-Host '  警告：还没有证书，程序会退回自签名证书。' -ForegroundColor Yellow
    Write-Host '  自签名证书的 SAN 只含本机地址，不含浮动地址，' -ForegroundColor Yellow
    Write-Host '  手机通过浮动地址访问时会报名称不匹配。' -ForegroundColor Yellow
    Write-Host '  请先运行 make-ha-cert.py 生成证书，再用 -TlsCertFile/-TlsKeyFile 重新执行本脚本。' -ForegroundColor Yellow
}

# ---- 3. 传输账号与共享 ---------------------------------------------------
Write-Host '[3/8] 创建传输账号与共享目录' -ForegroundColor Cyan
if (-not $TransportPassword) {
    $TransportPassword = Read-PlainPassword "请输入传输账号 $($Cfg.TransportUser) 的密码（两台必须一致）"
}
if (-not $TransportPassword) { throw '传输账号密码不能为空。' }

$secure = ConvertTo-SecureString $TransportPassword -AsPlainText -Force
if (Get-LocalUser -Name $Cfg.TransportUser -ErrorAction SilentlyContinue) {
    Set-LocalUser -Name $Cfg.TransportUser -Password $secure
    Write-Host "  已重置传输账号 $($Cfg.TransportUser) 的密码"
} else {
    New-LocalUser -Name $Cfg.TransportUser -Password $secure -PasswordNeverExpires `
        -Description 'DeviceManager 双机互备传输账号' | Out-Null
    Write-Host "  已创建传输账号 $($Cfg.TransportUser)"
}

$sharePath = Join-Path $Cfg.HaDir 'share'
New-Item -ItemType Directory -Force -Path (Join-Path $sharePath 'backups') | Out-Null
$readAccount = "$env:COMPUTERNAME\$($Cfg.TransportUser)"
if (Get-SmbShare -Name $Cfg.ShareName -ErrorAction SilentlyContinue) {
    Remove-SmbShare -Name $Cfg.ShareName -Force
}
New-SmbShare -Name $Cfg.ShareName -Path $sharePath -ReadAccess $readAccount | Out-Null
Write-Host "  已共享 \\$env:COMPUTERNAME\$($Cfg.ShareName) -> $sharePath（只读给 $readAccount）"

# ---- 4. 防火墙 -----------------------------------------------------------
Write-Host '[4/8] 配置防火墙' -ForegroundColor Cyan
if ($SkipFirewall) {
    Write-Host '  已按参数要求跳过' -ForegroundColor Yellow
} else {
    $appRule = @{
        Direction = 'Inbound'; Protocol = 'TCP'; LocalPort = $Cfg.Port; Profile = 'Any' }
    if ($Cfg.RestrictAppToVip) { $appRule['LocalAddress'] = $Cfg.Vip }
    New-FirewallRuleIfMissing "DeviceManager HA (TCP $($Cfg.Port))" $appRule
    New-FirewallRuleIfMissing 'DeviceManager HA (SMB 445)' @{
        Direction = 'Inbound'; Protocol = 'TCP'; LocalPort = 445; Profile = 'Any' }
    New-FirewallRuleIfMissing 'DeviceManager HA (ICMPv4 Echo)' @{
        Direction = 'Inbound'; Protocol = 'ICMPv4'; IcmpType = 8; Profile = 'Any' }
    if ($Cfg.RestrictAppToVip) {
        Write-Host "  业务端口只允许通过浮动地址 $($Cfg.Vip) 访问（备机真实 IP 连不上，避免拿到旧数据）"
    }
}

# ---- 5. 凭据文件 ---------------------------------------------------------
Write-Host '[5/8] 保存凭据（DPAPI 机器级加密）' -ForegroundColor Cyan
Save-HaSecret 'transport' @{ user = $Cfg.TransportUser; password = $TransportPassword } $Cfg
Write-Host '  已保存 transport.cred'

# ---- 6. 应用同步账号 -----------------------------------------------------
Write-Host '[6/8] 准备应用同步账号' -ForegroundColor Cyan
if (-not (Test-AppRunning $Cfg)) {
    Write-Host '  程序未运行，正在启动以创建账号...'
    Start-HaApp $Cfg
}
if (-not (Wait-HaApp $Cfg 90)) {
    throw "程序在 $($Cfg.Port) 端口没有就绪，请手动启动一次 DeviceManager 后重新运行本脚本。"
}

if (-not $AdminUser) { $AdminUser = Read-Host -Prompt '请输入现有应用管理员用户名（默认 admin）' }
if (-not $AdminUser) { $AdminUser = 'admin' }
if (-not $AdminPassword) { $AdminPassword = Read-PlainPassword "请输入应用管理员 $AdminUser 的密码" }
if (-not $SyncPassword) { $SyncPassword = Read-PlainPassword "请设置应用同步账号 $SyncUser 的密码（两台必须一致）" }
if (-not $SyncPassword) { throw '同步账号密码不能为空。' }

$loginBody = @{ username = $AdminUser; password = $AdminPassword } | ConvertTo-Json
try {
    $loginResp = Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/auth/login" -Method Post `
        -ContentType 'application/json' -Body $loginBody -TimeoutSec 60
} catch {
    throw "应用管理员登录失败：$($_.Exception.Message)"
}
$hdr = @{ Authorization = "Bearer $($loginResp.access_token)" }

$existing = $null
try {
    $users = Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/users" -Headers $hdr -TimeoutSec 60
    $existing = $users | Where-Object { $_.username -eq $SyncUser } | Select-Object -First 1
} catch { }

if ($existing) {
    $update = @{ password = $SyncPassword; role = 'admin'; is_active = $true; must_change_password = $false } | ConvertTo-Json
    Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/users/$($existing.id)" -Method Put `
        -Headers $hdr -ContentType 'application/json' -Body $update -TimeoutSec 60 | Out-Null
    Write-Host "  已更新同步账号 $SyncUser"
} else {
    $create = @{ username = $SyncUser; password = $SyncPassword; display_name = '双机互备同步账号'; role = 'admin' } | ConvertTo-Json
    $created = Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/users" -Method Post `
        -Headers $hdr -ContentType 'application/json' -Body $create -TimeoutSec 60
    $update = @{ must_change_password = $false } | ConvertTo-Json
    Invoke-RestMethod -Uri "http://127.0.0.1:$($Cfg.Port)/api/users/$($created.id)" -Method Put `
        -Headers $hdr -ContentType 'application/json' -Body $update -TimeoutSec 60 | Out-Null
    Write-Host "  已创建同步账号 $SyncUser（管理员角色）"
}
Save-HaSecret 'sync' @{ user = $SyncUser; password = $SyncPassword } $Cfg
Write-Host '  已保存 sync.cred'

# ---- 7. 计划任务 ---------------------------------------------------------
Write-Host '[7/8] 注册计划任务' -ForegroundColor Cyan
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$agentScript = Join-Path $PSScriptRoot 'ha-agent.ps1'

$agentAction = New-ScheduledTaskAction -Execute $psExe `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$agentScript`""
$agentTrigger = New-ScheduledTaskTrigger -AtStartup
$agentPrincipal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$agentSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'DMHA-Agent' -Action $agentAction -Trigger $agentTrigger `
    -Principal $agentPrincipal -Settings $agentSettings -Force | Out-Null

$guardAction = New-ScheduledTaskAction -Execute $psExe `
    -Argument "-NoProfile -ExecutionPolicy Bypass -Command `"Start-ScheduledTask -TaskName 'DMHA-Agent'`""
$guardTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) `
    -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
Register-ScheduledTask -TaskName 'DMHA-Agent-Guard' -Action $guardAction -Trigger $guardTrigger `
    -Principal $agentPrincipal -Settings (New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew) -Force | Out-Null
Write-Host '  已注册 DMHA-Agent（开机自启）与 DMHA-Agent-Guard（每 5 分钟守护）'

# ---- 8. 启动 -------------------------------------------------------------
Write-Host '[8/8] 启动互备代理' -ForegroundColor Cyan
# 先停再启：代理进程需要重新读取机器级环境变量（证书路径）
Stop-ScheduledTask -TaskName 'DMHA-Agent' -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Start-ScheduledTask -TaskName 'DMHA-Agent'
Start-Sleep -Seconds 3
$state = (Get-ScheduledTask -TaskName 'DMHA-Agent').State
Write-Host "  DMHA-Agent 状态：$state"

Write-Host ''
Write-Host '===== 安装完成 =====' -ForegroundColor Green
Write-Host '接下来：'
Write-Host ("  1. 把 $secretPath 复制到另一台的 $($Cfg.AppDir)\secret.key，并核对哈希一致")
Write-Host ("  2. 把 {0} 与 {1} 复制到另一台的同名路径" -f $certPath, $keyPath)
Write-Host '  3. 在另一台执行同样的 install-ha.ps1（传输账号与同步账号密码必须一致）'
Write-Host '  4. 两台都装好后运行 .\failback.ps1 -Stage Status 查看状态'
Write-Host ("  5. 客户端与手机统一填 https://{0}:{1}" -f $Cfg.Vip, $Cfg.Port)
Write-Host ''
