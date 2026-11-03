# ============================================================
#  设备管理器 · 双机互备配置
#  两台服务器各放一份，只改「逐台修改」的项。
#  文件必须存为 UTF-8（带 BOM），否则中文注释会乱码。
# ============================================================
@{
    # ---------------- 逐台修改 ----------------
    Role           = 'master'          # 'master' = A 主机；'backup' = B 备机。两台必须一主一备。
    NodeIp         = '192.168.1.10'    # 本机真实业务 IP
    PeerIp         = '192.168.1.11'    # 对端真实业务 IP
    InterfaceAlias = 'Ethernet'        # 承载浮动地址的网卡名（Get-NetAdapter 里的 Name）

    # ---------------- 两台必须完全一致 ----------------
    Vip             = '192.168.1.50'   # 对外浮动地址：桌面端、手机、APK 只填这个
    VipPrefixLength = 24
    Port            = 8000
    ShareName       = 'DMHA'           # 对端读取快照用的共享名
    TransportUser   = 'dmha'           # 两台同名的传输账号，install-ha.ps1 会创建

    # $true  = 业务端口只允许从浮动地址访问，防止有人误连备机拿到旧数据
    # $false = 浮动地址和两台真实 IP 都能访问（排障时可临时改成 $false）
    RestrictAppToVip = $true

    # ---------------- 路径 ----------------
    AppDir      = 'D:\DeviceManager'   # DeviceManager.exe 所在目录
    ExeName     = 'DeviceManager.exe'
    ProcessName = 'DeviceManager'
    HaDir       = 'D:\DMHA'            # 互备工作目录：日志 / 凭据 / 共享快照

    # ---------------- 时序参数 ----------------
    HeartbeatSeconds     = 3     # 心跳周期（秒）
    HeartbeatFailCount   = 3     # 连续几次探不到对端才接管，约 9 秒
    ColdBootGraceSeconds = 300   # 冷启动后一直没见过对端，等这么久再强制接管
    SyncIntervalSeconds  = 300   # 数据跟随间隔（= 切换时的最大数据丢失窗口）
    KeepShareSnapshots   = 2     # 共享目录保留几份快照
}
