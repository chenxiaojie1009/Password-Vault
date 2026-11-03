# ============================================================
#  设备管理器 · 双机互备回切工具
#  自动切换只做「主机 -> 备机」这一个方向；把浮动地址切回原主机
#  必须人工执行，因为回切会反转数据方向，必须有人确认不会丢数据。
#
#  标准三步：
#    1) 在【原主机】上：  .\failback.ps1 -Stage Prepare
#    2) 在【当前备机】上：.\failback.ps1 -Stage Release
#    3) 原主机的代理会在几秒内自动接管，无需其他操作
#  中途反悔：在【原主机】上执行 .\failback.ps1 -Stage Resume
# ============================================================
#requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateSet('Status', 'Prepare', 'Release', 'Resume')]
    [string]$Stage = 'Status'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

$Cfg = Get-HaConfig
Initialize-HaEnv $Cfg

function Get-PeerHoldsVip {
    param($Cfg)
    return ((-not (Test-VipHeld $Cfg)) -and (Test-VipTaken $Cfg))
}

function Show-HaStatus {
    param($Cfg)
    $held = Test-VipHeld $Cfg
    $alive = Test-Icmp $Cfg.PeerIp 1000
    $taken = Test-VipTaken $Cfg

    Write-Host ''
    Write-Host '===== 双机互备状态 =====' -ForegroundColor Cyan
    Write-Host ("本机角色          : {0}" -f $Cfg.Role)
    Write-Host ("本机 IP / 对端 IP : {0} / {1}" -f $Cfg.NodeIp, $Cfg.PeerIp)
    Write-Host ("浮动地址          : {0}" -f $Cfg.Vip)
    Write-Host ("本机持有浮动地址  : {0}" -f $(if ($held) { '是' } else { '否' }))
    Write-Host ("浮动地址有响应    : {0}" -f $(if ($taken) { '是' } else { '否' }))
    Write-Host ("推断对端持有      : {0}" -f $(if ((Get-PeerHoldsVip $Cfg)) { '是' } else { '否' }))
    Write-Host ("对端可达          : {0}" -f $(if ($alive) { '是' } else { '否' }))
    Write-Host ("本机程序运行      : {0}" -f $(if (Test-AppRunning $Cfg) { '是' } else { '否' }))
    Write-Host ("程序被暂停拉起    : {0}" -f $(if (Test-AppHold $Cfg) { '是（回切准备中）' } else { '否' }))
    $stateFile = Join-Path $Cfg.HaDir 'last-applied.txt'
    $last = ''
    if (Test-Path $stateFile) { $last = (Get-Content $stateFile -Raw).Trim() }
    Write-Host ("最后应用的快照    : {0}" -f $(if ($last) { $last } else { '（无）' }))
    Write-Host ''
}

switch ($Stage) {

    'Status' { Show-HaStatus $Cfg }

    'Prepare' {
        Write-Host '--- 回切第 1 步：把对端最新数据同步到本机并暂停本机程序 ---' -ForegroundColor Cyan

        if (Test-VipHeld $Cfg) {
            throw "本机仍持有浮动地址 $($Cfg.Vip)，当前无需回切。"
        }
        if (-not (Test-Icmp $Cfg.PeerIp 1000)) {
            throw "对端 $($Cfg.PeerIp) 不可达，无法取回最新数据。请等对端恢复后再回切。"
        }
        if (-not (Test-VipTaken $Cfg)) {
            Write-Host '警告：当前没有任何一方持有浮动地址，服务可能已经中断。' -ForegroundColor Yellow
        }

        Set-AppHold $Cfg
        Stop-HaApp $Cfg

        $share = Connect-HaPeerShare $Cfg
        if (-not $share) { throw "无法访问对端共享 \\$($Cfg.PeerIp)\$($Cfg.ShareName)" }

        $snapDir = Join-Path $share 'backups'
        $ready = Get-ChildItem $snapDir -Filter 'snapshot_*.ready' -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending
        if (-not $ready) { throw '对端共享目录里没有可用快照，请确认对端代理正在运行。' }

        $ts = $ready[0].BaseName -replace '^snapshot_', ''
        Apply-HaSnapshot $Cfg -Ts $ts -DbPath (Join-Path $snapDir "backup_$ts.db") `
            -ZipPath (Join-Path $snapDir "uploads_$ts.zip") `
            -NonePath (Join-Path $snapDir "uploads_$ts.none") -NoStart
        Set-Content -Path (Join-Path $Cfg.HaDir 'last-applied.txt') -Value $ts -Encoding ASCII
        Write-HaLog "回切准备完成，已同步对端快照 $ts，本机程序暂停" 'WARN' $Cfg

        Write-Host ''
        Write-Host "第 1 步完成：本机数据已是 $ts，程序处于暂停状态。" -ForegroundColor Green
        Write-Host "下一步：到【当前正在服务的机器】上执行  .\failback.ps1 -Stage Release" -ForegroundColor Yellow
        Write-Host '（该步会让桌面端与手机端中断约 3-10 秒，请先通知使用者）' -ForegroundColor Yellow
        Write-Host '反悔可执行  .\failback.ps1 -Stage Resume' -ForegroundColor DarkGray
    }

    'Release' {
        Write-Host '--- 回切第 2 步：释放本机持有的浮动地址 ---' -ForegroundColor Cyan

        if (-not (Test-VipHeld $Cfg)) {
            Write-Host '本机没有持有浮动地址，无需释放。' -ForegroundColor Yellow
            break
        }
        Write-Host "即将释放浮动地址 $($Cfg.Vip)：桌面端与手机端会中断约 3-10 秒。" -ForegroundColor Yellow
        Remove-HaVip $Cfg
        Write-HaLog "已释放浮动地址 $($Cfg.Vip)（人工回切）" 'WARN' $Cfg

        Write-Host ''
        Write-Host '第 2 步完成：浮动地址已释放，原主机将在几秒内自动接管。' -ForegroundColor Green
        Write-Host '本机无需再操作，它会自动转为备机并跟随对端数据。' -ForegroundColor Green
    }

    'Resume' {
        Clear-AppHold $Cfg
        Start-HaApp $Cfg
        Write-HaLog '回切已中止，恢复本机程序自动拉起' 'WARN' $Cfg
        Write-Host '已中止回切：程序恢复运行。若本机仍持有浮动地址，服务不受影响。' -ForegroundColor Green
    }
}
