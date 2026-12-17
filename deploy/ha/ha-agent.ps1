# ============================================================
#  设备管理器 · 双机互备常驻代理
#  两台服务器各跑一份，负责：
#    1. 心跳探测对端，必要时抢占浮动地址
#    2. 持有浮动地址时，定期把一致性快照发布到共享目录
#    3. 未持有浮动地址时，定期跟随对端数据
#    4. 保证 DeviceManager 常驻运行（两台都是"热"的）
#  由计划任务 DMHA-Agent 以 SYSTEM 身份常驻运行。
# ============================================================
#requires -Version 5.1

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

$Cfg = Get-HaConfig
Initialize-HaEnv $Cfg

if ($Cfg.Role -ne 'master' -and $Cfg.Role -ne 'backup') {
    Write-HaLog "ha-config.ps1 里的 Role 只能是 master 或 backup，当前是 '$($Cfg.Role)'" 'ERROR' $Cfg
    exit 1
}

$startTime = Get-Date
$script:peerSeenAlive = $false
$script:peerFailCount = 0
$script:lastSyncAt = [datetime]::MinValue
$script:busy = $false
$script:notifiedPeerHolds = $false

Write-HaLog "互备代理启动：角色=$($Cfg.Role) 本机=$($Cfg.NodeIp) 对端=$($Cfg.PeerIp) 浮动地址=$($Cfg.Vip)" 'INFO' $Cfg

while ($true) {
    $loopStart = Get-Date
    try {
        $flag = Get-Item -LiteralPath (Join-Path $Cfg.AppDir 'upgrade_applying.flag') -ErrorAction SilentlyContinue
        if ($flag -and ((Get-Date) - $flag.LastWriteTime).TotalMinutes -lt 10) {
            Start-Sleep -Seconds $Cfg.HeartbeatSeconds
            continue
        }
        $held = Test-VipHeld $Cfg
        $peerAlive = Test-Icmp $Cfg.PeerIp 1000

        if ($peerAlive) {
            $script:peerSeenAlive = $true
            $script:peerFailCount = 0
        } else {
            $script:peerFailCount++
        }

        # ---- 1. 程序常驻：两台都保持 DeviceManager 在跑，切换时无需冷启动 ----
        if ((-not $script:busy) -and (-not (Test-AppHold $Cfg)) -and (-not (Test-AppRunning $Cfg))) {
            Write-HaLog '程序未运行，正在拉起' 'WARN' $Cfg
            Start-HaApp $Cfg
        }

        # ---- 2. 浮动地址决策 ----
        # 原则：谁都不会主动释放浮动地址；只在确认「无人持有」时才去抢。
        # 因此同一时刻最多一台持有，不会出现地址冲突。
        if ((-not $held) -and (-not $script:busy)) {
            $shouldTake = $false

            if ($Cfg.Role -eq 'backup') {
                if ($script:peerSeenAlive) {
                    # 见过主机存活，现在连续探不到 → 主机真的挂了，接管
                    if ((-not $peerAlive) -and ($script:peerFailCount -ge $Cfg.HeartbeatFailCount)) { $shouldTake = $true }
                } elseif (((Get-Date) - $startTime).TotalSeconds -gt $Cfg.ColdBootGraceSeconds -and -not $peerAlive) {
                    # 开机后一直没见过主机（例如主机根本没起来）→ 超时后强制接管
                    $shouldTake = $true
                }
            } else {
                # 主机只在「浮动地址无人应答」时补位，覆盖双方同时重启的场景。
                # 主机绝不从备机手里抢回地址，回切必须人工执行 failback.ps1。
                $shouldTake = $true
            }

            if ($shouldTake) {
                if (Test-VipTaken $Cfg) {
                    # 有人持有（通常是备机已接管）。保持待机，不抢占、不刷日志。
                    if (-not $script:notifiedPeerHolds) {
                        Write-HaLog "浮动地址 $($Cfg.Vip) 已被对端持有，本机保持待机；回切请运行 failback.ps1 -Stage Prepare" 'WARN' $Cfg
                        $script:notifiedPeerHolds = $true
                    }
                } else {
                    Start-Sleep -Milliseconds 1500   # 二次确认，避开双方同时动作
                    if (Test-VipTaken $Cfg) {
                        Write-HaLog '二次确认发现浮动地址已被占用，本次放弃抢占' 'WARN' $Cfg
                    } else {
                        Write-HaLog "对端不可达，本机接管浮动地址 $($Cfg.Vip)" 'WARN' $Cfg
                        Add-HaVip $Cfg
                        Start-Sleep -Seconds 1
                        $held = $true
                        $script:notifiedPeerHolds = $false
                        Clear-AppHold $Cfg
                        if (-not (Test-AppRunning $Cfg)) { Start-HaApp $Cfg }
                    }
                }
            }
        } elseif ($held) {
            $script:notifiedPeerHolds = $false
        }

        # ---- 3. 数据角色 ----
        if ((-not $script:busy) -and (((Get-Date) - $script:lastSyncAt).TotalSeconds -ge $Cfg.SyncIntervalSeconds)) {
            $script:lastSyncAt = Get-Date
            $script:busy = $true
            try {
                if ($held) { Invoke-HaSnapshotPublish $Cfg } else { Invoke-HaFollowSync $Cfg }
            } catch {
                Write-HaLog "数据同步失败：$($_.Exception.Message)" 'ERROR' $Cfg
            } finally {
                $script:busy = $false
            }
        }
    } catch {
        Write-HaLog "心跳周期异常：$($_.Exception.Message)" 'ERROR' $Cfg
    }

    $elapsed = ((Get-Date) - $loopStart).TotalSeconds
    $sleep = $Cfg.HeartbeatSeconds - $elapsed
    if ($sleep -gt 0) { Start-Sleep -Seconds $sleep }
}
