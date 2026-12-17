# 🔐 设备管理器 (Device Manager)

内网设备账号密码管理工具 — 集中管理服务器、交换机、路由器等设备的账号密码，支持按设备分级权限、涉网管控、审计日志、备份还原。

## 📥 下载

本地 Windows 构建见 `deploy/`。已发布版本见 [Releases](https://github.com/chenxiaojie1009/Password-Vault/releases/latest)。

- `DeviceManager.exe` — Windows 独立可执行文件（当前版本 **261217**，免安装 Python）
- `DeviceManager-Windows-v261217.zip` — Windows 免安装包，含程序、版本信息、启动及守护脚本。新安装时解压到可写目录，双击 `启动.vbs`。已有数据的用户请先阅读下方「Windows 在线升级」。
- `DeviceManager-v261216.apk` — Android 客户端（重新构建过，签名与旧版不同，需先卸载旧版再安装）
- `DeviceManager-upgrade-v261217.zip` — 在线升级包（内含 `DeviceManager.exe` + `version.json`，供「系统升级」页面上传）
- `version.json` — 版本信息，自建在线升级包时与 `DeviceManager.exe` 一起打 zip

## ✨ 功能

### 设备管理
- 🖥️ **设备管理** — 服务器 / 交换机 / 纵加设备 / 路由器 / 防火墙 / 存储设备 / 工作站 / 自定义
- 🌐 **多 IP / MAC** — 每个设备支持多个 IP 地址和 MAC 地址（可带标签）
- 🔴 **涉网管控** — 标记涉网设备，viewer/editor 无权查看，operator/admin 可查看
- 🔑 **密码加密与按需解密** — 设备密码和密码历史均以 Fernet 加密存储；常规接口不返回密码，只有 admin/operator 通过设备等级与涉网权限校验后才能按单条查看
- 📎 **文件附件** — 设备支持上传压缩包/Word/Excel/PPT/PDF/图片/文本等附件，单文件 ≤100MB，跟随设备权限

### 权限体系（按设备分级）
| 角色 | 可创建等级 | 可查看等级 | 可编辑/删除等级 | 查看涉网 | 用户管理 | 系统配置 |
|------|-----------|-----------|---------------|---------|---------|---------|
| **管理员** admin | 一级~四级 | 全部 | 全部 | ✅ | ✅ | ✅ |
| **运维者** operator | 一级~三级 | 一级~三级 | 一级~三级 | ✅ | ❌ | ❌ |
| **编辑者** editor | 一级~二级 | 一级~二级 | 一级~二级 | ❌ | ❌ | ❌ |
| **查看者** viewer | 一级 | 一级 | 一级 | ❌ | ❌ | ❌ |

### 审计与历史
- 📜 **密码历史** — 记录变更时间、设备、账号、操作人、原因；旧密码加密留档并按权限单独解密
- 📝 **审计日志** — 登录/增删改/导出/导入 全部记录可追溯
- 📊 **Excel 导出** — 含涉网标记列，支持合并导出（密码+用户双 Sheet）
- 📥 **批量导入** — 设备/用户均可 Excel 批量导入

### 备份与还原
- 💾 **自动备份** — 每天凌晨 2:00，保留最近 30 份，旧备自动清理；备份同时打包附件
- 📦 **手动备份** — Web 页面一键备份，下载到本地
- 🔄 **上传还原** — 上传 .db 备份文件，还原前自动备份当前数据
- 📁 **历史管理** — 查看/还原/下载所有历史备份
- 🧳 **整包迁移** — 备份与还原页可下载/导入整包迁移包（数据库 + 加密密钥 `secret.key` + 全部附件）；换机后设备密码可正常解密

### 其他
- 📊 **数据概览** — 首页仪表盘：设备/账号/用户/今日操作统计 + 类型分布 + 最近活动（管理员可见）
- 🔒 **首次改密** — 新用户首次登录强制修改默认密码
- 🛡️ **密码强度** — 5 维度评分（长度/大小写/数字/特殊字符），修改密码时实时显示强度条
- 🎨 **界面与动效** — 分组导航、`Ctrl+K` 搜索、移动端抽屉、设备表格和卡片视图。系统开启减少动态效果时，跳过入场和图表动画。
- 📱 **移动端适配** — PWA 支持，手机添加到主屏幕，小屏自动切换卡片布局；另有 **Android APK**（`android/` 目录）可打包安装
- 🕐 **北京时间** — 所有时间戳使用 UTC+8

### v261217 更新
- 登录页、导航、首页和升级页采用统一的青绿色主题。首页可查看近七天操作趋势，点击设备类型即可筛选设备。
- 宽屏先展示完整列表和筛选工具，选择设备后进入双栏，可在左侧继续搜索。手机端优化了筛选、详情与操作按钮。
- 升级由独立进程接管，增加版本验证、失败回退和升级记录。数据库、备份、密钥与附件统一按安装目录定位。

### v261216 更新
- 🖥️ **宽屏左右分栏** — 左侧设备列表收紧为紧凑列表，右侧详情占主要宽度，两栏各自滚动
- 🎯 **操作随手可点** — 宽屏左侧每个设备行都有查看 / 编辑 / 删除按钮；中等宽度表格把「操作」列固定在右侧；手机/平板用卡片，设备名与操作同屏可见
- 📱 **手机 / 平板详情** — 详情弹窗居中且不超出屏幕，内容自行滚动，长备注与附件名自动换行
- 📋 **账号列表** — 调整列宽避免横向裁切，窄屏改为账号卡片
- 🧳 **整包迁移** — 导出/导入迁移包（数据库 + `secret.key` + 附件），换机还原后设备密码不再出现「解密失败」
- 🛠️ **还原可靠性** — 还原改走 SQLite 在线备份接口，修复 WAL 模式下重启后旧数据回滚、刚还原的数据丢失的问题

### v26.11.02 体验与安全优化
- 🔎 **全局搜索升级** — `Ctrl+K` 同时搜索页面与设备，选中设备直接打开详情
- 🧭 **设备列表** — 关键词防抖、设备分级 / 涉网筛选、筛选条件同步地址栏、筛选结果计数与一键重置
- 🔐 **密码查看体验** — 设备密码与历史密码按需解密后 30 秒自动隐藏，复制有提示；详情弹窗显示密码强度
- 📊 **仪表盘** — 近 7 天操作趋势迷你图、涉网设备数量、弱密码明细（设备 / 账号 / 强度 / 建议，不返回明文）
- 📤 **审计日志** — 服务端分页总数、日期快捷预设、按筛选条件导出 UTF-8 CSV（Excel 可直接打开）
- 🛡️ **后端加固** — 登录失败 5 次 / 5 分钟限流、失败登录留痕、安全响应头、API 禁止缓存、SQLite WAL + 关键索引、设备列表消除 N+1 查询
- ⚡ **前端质量** — 页面按需加载、错误边界、请求竞态取消、公共工具与防抖 Hook、密码强度改为本地实时计算

### v4.0 安全加固（全新）
- 🔑 **密钥自动生成** — 首次启动在程序目录生成唯一加密密钥 `secret.key`（环境变量 `DM_SECRET_KEY` 优先），不再使用硬编码默认密钥；请单独备份该文件
- 🔒 **局域网自动 HTTPS** — 首次启动自动生成自签名证书（`tls.crt` / `tls.key`），同端口双监听：`127.0.0.1` 明文 HTTP 供桌面、局域网 IP 走 HTTPS 供手机；局域网明文 API 请求返回 `426`
- 👁️ **密码按需解密** — 设备密码与历史密码不再随列表接口返回，改为单条授权接口（`/api/accounts/{id}/password`、`/api/password-history/{id}/password`）实时解密，仅 admin/operator 且通过等级与涉网校验后可查看
- 🧹 **历史数据迁移** — 旧版本以明文留存的历史密码在服务首次启动时自动加密
- 🧱 **跨域收敛** — CORS 不再放通任意来源，仅保留必要的方法与请求头
- 📱 **Android 强制 HTTPS** — APK 禁用明文流量与混合内容，服务器地址自动规范化为 `https://` 并补默认端口；自签名证书首次连接按 SHA-256 指纹确认后记住（TOFU）

> 升级到 v4.0：首次启动会自动生成 `secret.key`，请与数据库分开备份；局域网/手机访问仍需先配置 TLS 证书。若旧库中的设备密码是用旧版硬编码密钥加密的，可临时用 `DM_SECRET_KEY=device-manager-secret-change-in-production` 启动以继续解密（随后请尽快改为本机唯一密钥）。

### Windows 在线升级

**旧版升级失败时，首次安装修复版需要手动替换程序。** 先确认实际使用的数据库位置，旧版本可能将数据库写在启动时的工作目录。停止守护脚本和服务后备份整个安装目录，另行保管密钥。若数据库位于其他位置，请在停机状态下将实际使用的 `device_manager.db` 及同名 `-wal`、`-shm` 文件一并放入程序目录，遇到已有库先核对，避免覆盖。保留原有 `secret.key`、`uploads/`、TLS 文件和环境变量。用新版 EXE 替换旧程序，使用守护或双机互备的部署还需同步更新对应脚本，保留原有 HA 配置。重新启动后确认版本、设备数量和密码解密。

1. 管理员进入「系统管理 → 系统升级」。上传来自可信渠道的 ZIP，根目录包含 `DeviceManager.exe` 和 `version.json`，压缩包与程序各不超过 300 MB。页面可核对版本、更新说明和 EXE 的 SHA-256。包内校验值用于检查文件一致性，不能证明发布者身份。
2. 确认后系统创建数据库快照并备份附件，暂时停止接收新的数据修改请求。请在维护时段操作，留足备份、程序副本和解包所需磁盘空间。备份或更新进程准备失败时保留当前服务。
3. 服务重启后更新进程会核对本次启动标识、服务状态和实际版本号。启动失败或版本不符时尝试回退程序。新版必须支持同一升级检查接口。源码环境只能上传和校验。
4. 失败时查看 `upgrade/upgrade.log`、`upgrade/status.json` 和 `server.log`。若自动恢复失败，停止服务及守护脚本，保留现场备份，使用对应的 `DeviceManager_old_*.exe` 副本恢复程序。自动回退只处理程序文件，数据库需要还原时请单独使用升级前的备份。

## 🚀 快速开始

下载 `deploy` 文件夹到目标 Windows 机器，无需安装 Python：

```powershell
# 双击 启动.vbs（静默启动，无黑框）
# 浏览器自动打开 http://127.0.0.1:8000
```

> 首次启动会在程序目录自动生成 `secret.key`（本机唯一的 JWT / 设备密码加密密钥），并弹窗提示一次。**请把 `secret.key` 与数据库分开备份**；丢失后已加密的设备密码将无法解密。需要自定义密钥时，用环境变量 `DM_SECRET_KEY` 覆盖即可（优先级最高）。

> 默认管理员：`admin` / `admin123`（首次登录需修改密码）

> 首次启动自动创建 `device_manager.db`（SQLite），上传的附件存放在 `uploads/` 目录。

### 手机 / 局域网访问（v4.0 起自动 HTTPS）
1. 手机和电脑连同一 WiFi（手机需能访问本机，Windows 网络为「公用」时默认不拦）
2. 启动程序：首次启动会弹窗给出**局域网地址**（形如 `https://192.168.1.132:8000`）与**证书 SHA-256 指纹**，同时写进 `server.log`
3. 手机安装 APK，服务器地址填该地址（只填 IP 也会自动补 `:8000`）
4. 首次连接会提示「服务器证书未受信任」：核对指纹后点「信任并继续」，之后同一张证书不再提示
5. 桌面端不受影响，继续用 `http://127.0.0.1:8000`（回环明文，浏览器不会弹证书警告）

同一端口上双监听：`127.0.0.1:8000` 走明文 HTTP（只有本机能连，供桌面使用），`0.0.0.0:8000` 走 HTTPS（供局域网/手机）。局域网里不存在明文密码与 JWT 的落点。

自签名证书由程序首次启动自动生成到程序目录（`tls.crt` / `tls.key`），SAN 覆盖本机所有 IPv4、`127.0.0.1`、`::1`、`localhost` 与主机名，有效期 10 年；本机 IP 变化时自动重签（手机会再确认一次）。也可用自有证书覆盖：

```powershell
# 可选：覆盖自动生成的密钥与证书（不设置则用程序目录的 secret.key / tls.crt）
$env:DM_SECRET_KEY = "请使用密码管理器生成的长随机值"
$env:DM_TLS_CERT_FILE = "C:\certs\device-manager.crt"
$env:DM_TLS_KEY_FILE = "C:\certs\device-manager.key"
$env:DM_TLS_PORT = "8000"   # 可选：HTTPS 监听端口，默认与 DM_PORT 相同
.\DeviceManager.exe
```

把这些文件与数据库分开保管：`secret.key` 丢了设备密码解不开，`tls.key` 丢了手机会重新提示信任。旧版本遗留的密码历史会在服务首次启动时自动加密迁移。

### 手机 APK（推荐）
1. 安装 `deploy/DeviceManager-v261216.apk`（或运行 `android\build_apk.bat` 自行打包，版本号见 `android/version.properties`）
2. 每次打开先确认服务器地址（可修改），如 `https://192.168.1.132:8000`
3. 菜单可随时修改服务器地址 / 刷新 / 退出（退出需二次确认）
4. 手机需与服务器处于同一局域网
5. 自签名证书首次连接时按指纹确认一次；APK 记住该主机的证书指纹（TOFU），证书更换时会再次提示
6. v261216 的 APK 使用 Android 调试证书重新签名（原发布密钥库未随仓库提供）；**安装前需先卸载旧版**，卸载会清掉 APK 里保存的服务器地址

## 🛠 技术栈

| 层 | 技术 |
|---|------|
| 后端 | Python FastAPI + SQLAlchemy + SQLite |
| 前端 | React 19 + TypeScript + Ant Design 6 |
| 认证 | HTTPS + JWT + bcrypt（用户密码）/ Fernet（设备密码与历史） |
| 打包 | PyInstaller → 独立 EXE |
| 测试 | pytest 和 Windows 独立程序升级验证 |

## 📁 项目结构

```
device-manager/
├── backend/
│   ├── main.py              # FastAPI 后端（43 个端点）
│   ├── models.py             # 10 张数据库表
│   ├── schemas.py            # Pydantic 模型
│   ├── auth.py               # JWT + bcrypt + Fernet
│   ├── database.py           # SQLite 配置
│   ├── requirements.txt      # Python 依赖
│   ├── uploads/              # 设备附件存储目录
│   ├── updater.py            # 升级包处理与独立更新进程
│   └── tests/                # 自动化测试
├── frontend/
│   ├── src/
│   │   ├── pages/
│   │   │   ├── Login.tsx           # 登录 + 首次改密
│   │   │   ├── Dashboard.tsx       # 数据概览仪表盘（首页）
│   │   │   ├── DeviceList.tsx      # 设备列表（表格/卡片）
│   │   │   ├── DeviceForm.tsx      # 添加/编辑设备（含文件上传）
│   │   │   ├── PasswordHistory.tsx # 密码历史（含旧密码）
│   │   │   ├── AuditLog.tsx        # 审计日志
│   │   │   ├── UserManagement.tsx  # 用户管理（导入/导出）
│   │   │   └── BackupRestore.tsx   # 备份与还原
│   │   ├── components/       # AppLayout, DeviceModal, PasswordStrengthMeter
│   │   └── api/              # Axios 封装
│   └── public/               # icon.png, manifest.json
└── deploy/                   # 一键部署包
    ├── DeviceManager.exe     # 独立可执行文件
    ├── 启动.vbs               # 静默启动脚本
    └── backups/              # 自动备份目录
```

## 🔧 开发

```bash
# 后端
cd backend
pip install -r requirements.txt
python main.py              # → http://localhost:8000

# 前端
cd frontend
npm install
npm run dev                 # → http://localhost:3000

# 测试
cd backend
python -m pip install pytest httpx
python -m pytest tests/ -v
```

> 使用 Python 3.11 或更高版本。未指定 `DM_SECRET_KEY` 时自动加载或创建程序目录下的 `secret.key`。请单独备份。测试使用临时数据库。

## 📦 打包

```powershell
# 在项目根目录执行。先更新 deploy/version.json 的 version 和 changelog。
npm.cmd ci --prefix frontend
npm.cmd run build --prefix frontend
Set-Location backend
python -m pip install -r requirements.txt pyinstaller pytest httpx
python -m PyInstaller --noconfirm DeviceManager.spec
python package_upgrade.py
# backend/dist 下生成可执行文件、内含 SHA-256 的升级 ZIP 和 Windows 免安装包。
# 可选的本机验证，参数依次为支持新版升级机制的起始程序和目标包。
python tests/smoke_windows.py dist/DeviceManager.exe dist/DeviceManager-upgrade-v261217.zip
```

## 🔑 API 概览

### 认证
| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/auth/login` | 登录（返回 JWT） |
| POST | `/api/auth/change-password` | 修改密码 |

### 设备
| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/devices` | 设备列表（按角色等级+涉网过滤；支持 `keyword` / `device_type` / `device_level` / `network_involved` / 分页） |
| POST | `/api/devices` | 创建设备 |
| PUT | `/api/devices/{id}` | 更新设备 |
| DELETE | `/api/devices/{id}` | 删除设备 |

### 文件
| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/devices/{id}/files` | 查看设备文件列表 |
| POST | `/api/devices/{id}/files` | 上传文件（多文件） |
| GET | `/api/files/{id}/download` | 下载文件 |
| DELETE | `/api/files/{id}` | 删除文件 |

### 导出/导入
| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/export` | 导出设备列表 |
| POST | `/api/export/all` | 合并导出（密码+用户双sheet） |
| POST | `/api/import/xlsx` | 批量导入设备 |
| POST | `/api/users/import` | 批量导入用户 |

### 历史/审计
| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/password-history` | 密码历史（权限过滤，返回 `X-Total-Count`） |
| GET | `/api/audit-logs` | 审计日志（支持用户名/操作/日期筛选，返回 X-Total-Count） |
| GET | `/api/audit-logs/export` | 导出筛选后的审计日志 CSV（管理员） |
| GET | `/api/security/weak-passwords` | 弱密码账户明细（管理员 / 运维者，不返回明文） |
| GET | `/api/dashboard` | 数据概览统计（按角色过滤、近 7 天趋势 + 最近活动） |

### 备份与还原
| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/backups` | 备份列表 |
| POST | `/api/backups` | 手动备份 |
| GET | `/api/backups/download/{name}` | 下载备份 |
| POST | `/api/backups/restore` | 上传还原 |
| POST | `/api/backups/{name}/restore` | 历史还原 |
| GET | `/api/backups/migration/export` | 下载整包迁移包（库 + 密钥 + 附件） |
| POST | `/api/backups/migration/import` | 导入整包迁移包并重启生效 |

### 用户/配置
| 方法 | 路径 | 说明 |
|------|------|------|
| GET/POST | `/api/users` | 用户管理 |
| PUT | `/api/users/{id}` | 更新用户 |
| DELETE | `/api/users/{id}` | 删除用户 |
| GET/POST/DELETE | `/api/config/{key}` | 自定义设备类型/角色 |

### 在线升级
| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/upgrade/info` | 当前版本 / 待升级包 / 升级状态（管理员） |
| POST | `/api/upgrade/upload` | 上传升级包 zip（DeviceManager.exe + version.json） |
| POST | `/api/upgrade/apply` | 应用升级：自动备份 → 替换 exe → 自动重启 |
| POST | `/api/upgrade/cancel` | 取消待应用的升级包 |

## 📄 License

MIT
