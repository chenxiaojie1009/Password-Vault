"""
Password Manager Backend - FastAPI
"""
import os, sys, re, io, json, shutil, uuid, subprocess, threading, time, csv
from contextlib import asynccontextmanager
from datetime import datetime, timedelta
from typing import List, Optional

from fastapi import FastAPI, Depends, HTTPException, UploadFile, File, Query, Request, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, StreamingResponse, Response
from sqlalchemy.orm import Session, selectinload
from sqlalchemy import func, select, text
from apscheduler.schedulers.background import BackgroundScheduler

# Base directory: works both in dev and PyInstaller bundle
if getattr(sys, 'frozen', False):
    BASE_DIR = os.path.dirname(sys.executable)
    FRONTEND_DIR = os.path.join(sys._MEIPASS, "frontend", "dist")
else:
    BASE_DIR = os.path.dirname(os.path.abspath(__file__))
    FRONTEND_DIR = os.path.join(BASE_DIR, "..", "frontend", "dist")

# Redirect stdout/stderr for noconsole builds (uvicorn needs a valid fd)
if sys.stdout is None:
    sys.stdout = open(os.path.join(BASE_DIR, "server.log"), "a", encoding="utf-8")
if sys.stderr is None:
    sys.stderr = sys.stdout
from database import engine, get_db, Base
from models import (
    User, Device, DeviceIP, DeviceMAC, DeviceAccount,
    PasswordHistory, AuditLog, SystemConfig, DeviceVisibility, DeviceFile, beijing_now
)
from schemas import (
    LoginRequest, TokenResponse, UserCreate, UserResponse,
    DeviceCreate, DeviceUpdate, DeviceResponse, DeviceListItem,
    DeviceAccountCreate, DeviceAccountResponse, SecretResponse,
    IPCreate, IPResponse, MACCreate, MACResponse,
    PasswordHistoryResponse, AuditLogResponse,
    PasswordStrengthResult, BatchImportResult, BackupInfo, ExportRequest, ChangePasswordRequest,
    ResetPasswordRequest, UserUpdate, DeviceFileResponse, DeviceFileUploadResult,
)
from auth import (
    hash_password, verify_password, encrypt_password, decrypt_password,
    create_access_token, get_current_user, require_admin, require_write, require_operator, require_secret_access,
)
import tls_bootstrap

# ---- Device level helpers ----
# Role-level mapping: max device level each role can access
ROLE_MAX_LEVEL = {"admin": 4, "operator": 3, "editor": 2, "viewer": 1}
LEVEL_NUM = {"一级设备": 1, "二级设备": 2, "三级设备": 3, "四级设备": 4}


def role_max_level(role: str) -> int:
    """Max device level (1-4) a role can create/edit/view."""
    return ROLE_MAX_LEVEL.get(role, 1)


def device_level_num(level: str) -> int:
    """Convert device level string to number (default 1)."""
    return LEVEL_NUM.get(level or "", 1)


def allowed_levels(role: str) -> list:
    """List of level strings a role may access."""
    max_lv = role_max_level(role)
    return [lv for lv, n in LEVEL_NUM.items() if n <= max_lv]


def check_level_access(device_level: str, current_user: User, hidden: bool = False):
    """Raise 403/404 if role cannot access device of given level."""
    if device_level_num(device_level) > role_max_level(current_user.role):
        if hidden:
            raise HTTPException(status_code=404, detail="设备不存在")
        raise HTTPException(status_code=403, detail="无权操作该等级设备")


# ---- Login brute-force protection ----
LOGIN_MAX_ATTEMPTS = 5
LOGIN_WINDOW_SECONDS = 300
_login_failures: dict = {}
_login_failures_lock = threading.Lock()
# Used to keep response time similar for unknown users, avoiding username probing.
_DUMMY_PASSWORD_HASH = hash_password("device-manager-dummy-password")


def _login_key(username: str, request: Request) -> str:
    host = request.client.host if request.client else "unknown"
    return f"{(username or '').strip().lower()}|{host}"


def _prune_login_failures(now_ts: float) -> None:
    cutoff = now_ts - LOGIN_WINDOW_SECONDS
    for key, stamps in list(_login_failures.items()):
        recent = [s for s in stamps if s >= cutoff]
        if recent:
            _login_failures[key] = recent
        else:
            del _login_failures[key]


def _check_login_rate_limit(key: str) -> None:
    now_ts = time.time()
    with _login_failures_lock:
        _prune_login_failures(now_ts)
        stamps = _login_failures.get(key, [])
        if len(stamps) >= LOGIN_MAX_ATTEMPTS:
            retry_after = max(1, int(LOGIN_WINDOW_SECONDS - (now_ts - stamps[0])) + 1)
            raise HTTPException(
                status_code=429,
                detail=f"登录尝试过多，请在 {retry_after} 秒后重试",
                headers={"Retry-After": str(retry_after)},
            )


def _record_login_failure(key: str) -> None:
    with _login_failures_lock:
        _login_failures.setdefault(key, []).append(time.time())


def _clear_login_failures(key: str) -> None:
    with _login_failures_lock:
        _login_failures.pop(key, None)


# Indexes for databases created before these indexes existed. CREATE INDEX IF NOT
# EXISTS is cheap and idempotent, so it is safe to run on every startup.
_INDEX_SQL = (
    "CREATE INDEX IF NOT EXISTS ix_devices_level_type ON devices (device_level, device_type)",
    "CREATE INDEX IF NOT EXISTS ix_devices_updated ON devices (updated_at)",
    "CREATE INDEX IF NOT EXISTS ix_device_accounts_device ON device_accounts (device_id)",
    "CREATE INDEX IF NOT EXISTS ix_password_history_account_time ON password_history (account_id, changed_at)",
    "CREATE INDEX IF NOT EXISTS ix_device_ips_device_id ON device_ips (device_id)",
    "CREATE INDEX IF NOT EXISTS ix_device_macs_device_id ON device_macs (device_id)",
)


def _ensure_indexes() -> None:
    try:
        with engine.begin() as conn:
            for sql in _INDEX_SQL:
                conn.execute(text(sql))
    except Exception as exc:  # pragma: no cover - index creation must not block startup
        print(f"[DeviceManager] 创建数据库索引失败（可忽略）：{exc}", flush=True)

scheduler = BackgroundScheduler()
# 进程内可能同时跑两个监听器（回环 HTTP + 局域网 HTTPS），两者各自触发一次
# lifespan，因此初始化与调度器只能执行一份，避免重复启动/并发迁移。
_startup_lock = threading.Lock()
_startup_done = False


def _initialize_once():
    global _startup_done
    with _startup_lock:
        # Always make sure the schema/seed admin exist; this is idempotent and also
        # keeps tests that recreate the database in the same process working.
        db = next(get_db())
        try:
            _ensure_indexes()
            init_admin(db)
            if not _startup_done:
                migrate_legacy_plaintext_history(db)
        finally:
            db.close()
        if _startup_done:
            return
        # 清理上次升级残留标记（应用重启后视为升级完成）
        try:
            if os.path.exists(UPGRADE_APPLYING_FLAG):
                os.remove(UPGRADE_APPLYING_FLAG)
        except Exception:
            pass
        # 每天凌晨 2:00 自动备份
        scheduler.add_job(perform_backup, "cron", hour=2, minute=0,
                          id="daily_backup", replace_existing=True)
        scheduler.start()
        _startup_done = True


@asynccontextmanager
async def lifespan(app: FastAPI):
    _initialize_once()
    yield


app = FastAPI(title="Password Manager", version="261216", lifespan=lifespan)
# LAN clients must use TLS.  Without a certificate the executable binds to loopback
# only (see __main__), so passwords can never fall back to clear-text LAN HTTP.
app.add_middleware(CORSMiddleware, allow_origins=[], allow_credentials=False, allow_methods=["GET", "POST", "PUT", "DELETE"], allow_headers=["Authorization", "Content-Type"])

@app.middleware("http")
async def reject_insecure_lan_api(request: Request, call_next):
    """Do not accept API traffic from a LAN peer over unencrypted HTTP."""
    client_host = request.client.host if request.client else ""
    is_local = client_host in {"127.0.0.1", "::1", "localhost", "testclient"}
    forwarded_proto = request.headers.get("x-forwarded-proto", "").lower()
    is_https = request.url.scheme == "https" or forwarded_proto == "https"
    if request.url.path.startswith("/api/") and not is_local and not is_https:
        return Response(status_code=426, content="HTTPS is required for LAN access")
    return await call_next(request)


@app.middleware("http")
async def add_security_headers(request: Request, call_next):
    """Add conservative browser hardening headers to every response."""
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "SAMEORIGIN")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    response.headers.setdefault(
        "Permissions-Policy", "geolocation=(), microphone=(), camera=()"
    )
    if request.url.path.startswith("/api/"):
        # API responses may contain credentials or secrets; never cache them.
        response.headers.setdefault("Cache-Control", "no-store")
    return response

Base.metadata.create_all(bind=engine)
BACKUP_DIR = os.path.join(BASE_DIR, "backups")
os.makedirs(BACKUP_DIR, exist_ok=True)

UPLOAD_DIR = os.path.join(BASE_DIR, "uploads")
os.makedirs(UPLOAD_DIR, exist_ok=True)

# ---- Online Upgrade (v2.0) ----
APP_VERSION = "261216"
UPGRADE_DIR = os.path.join(BASE_DIR, "upgrade")
os.makedirs(UPGRADE_DIR, exist_ok=True)
UPGRADE_NEW_EXE = os.path.join(UPGRADE_DIR, "DeviceManager_new.exe")
UPGRADE_VERSION_FILE = os.path.join(UPGRADE_DIR, "version.json")
UPGRADE_APPLYING_FLAG = os.path.join(BASE_DIR, "upgrade_applying.flag")
MAX_UPGRADE_SIZE = 300 * 1024 * 1024  # 300 MB

MAX_UPLOAD_SIZE = 100 * 1024 * 1024  # 100 MB
# 设备附件允许的文件类型：文档 / 表格 / 演示 / 文本 / 图片 / 压缩包
ALLOWED_EXTENSIONS = {
    # Word / Excel / PDF / PPT / 文本
    '.doc', '.docx', '.xls', '.xlsx', '.pdf',
    '.ppt', '.pptx', '.txt', '.csv',
    # 图片
    '.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp', '.svg', '.ico', '.tif', '.tiff',
    # 压缩包
    '.zip', '.rar', '.7z', '.tar', '.gz', '.tgz', '.bz2', '.xz',
}


def init_admin(db: Session):
    if not db.query(User).filter(User.username == "admin").first():
        db.add(User(username="admin", password_hash=hash_password("admin123"),
                    display_name="Administrator", role="admin",
                    must_change_password=True))
        db.commit()


def migrate_legacy_plaintext_history(db: Session):
    """Encrypt history values written by versions that stored old_password in plain text."""
    changed = False
    for item in db.query(PasswordHistory).filter(PasswordHistory.old_password.isnot(None)).all():
        value = item.old_password or ""
        # Fernet tokens generated by this application always start with gAAAA.
        if value and not value.startswith("gAAAA"):
            item.old_password = encrypt_password(value)
            changed = True
    if changed:
        db.commit()


def write_audit(db: Session, user_id: int, action: str, target_type: str = "",
                target_id: int = None, detail: str = "", ip_address: str = ""):
    db.add(AuditLog(user_id=user_id, action=action, target_type=target_type,
                    target_id=target_id, detail=detail, ip_address=ip_address))
    db.commit()


def _account_to_response(a: DeviceAccount) -> DeviceAccountResponse:
    """Never include the cipher text or plain secret in normal device responses."""
    return DeviceAccountResponse(
        id=a.id, username=a.username, notes=a.notes, updated_at=a.updated_at,
    )


def check_password_strength(password: str) -> PasswordStrengthResult:
    score = 0; parts = []
    if len(password) >= 8: score += 1
    else: parts.append("至少8位")
    if re.search(r"[a-z]", password): score += 1
    else: parts.append("需要小写字母")
    if re.search(r"[A-Z]", password): score += 1
    else: parts.append("需要大写字母")
    if re.search(r"[0-9]", password): score += 1
    else: parts.append("需要数字")
    if re.search(r"[^a-zA-Z0-9]", password): score += 1
    else: parts.append("建议特殊字符")
    levels = {0: "weak", 1: "weak", 2: "fair", 3: "good", 4: "strong", 5: "strong"}
    level = levels.get(score, "weak")
    feedback = "; ".join(parts) if score < 4 else "密码强度良好"
    return PasswordStrengthResult(score=score, level=level, feedback=feedback)


# ---- Auth ----
@app.post("/api/auth/login", response_model=TokenResponse)
def login(body: LoginRequest, request: Request, db: Session = Depends(get_db)):
    key = _login_key(body.username, request)
    _check_login_rate_limit(key)

    user = db.query(User).filter(User.username == body.username).first()
    # Always run one bcrypt verification so a missing user does not answer faster.
    password_hash = user.password_hash if user else _DUMMY_PASSWORD_HASH
    password_ok = verify_password(body.password, password_hash)
    if not user or not password_ok:
        _record_login_failure(key)
        client_ip = request.client.host if request.client else ""
        write_audit(db, user.id if user else None, "login_failed", "system",
                    detail=f"用户 {body.username} 登录失败", ip_address=client_ip)
        raise HTTPException(status_code=401, detail="用户名或密码错误")
    _clear_login_failures(key)
    if not user.is_active:
        raise HTTPException(status_code=403, detail="账户已禁用")
    token = create_access_token(data={"sub": user.id})
    write_audit(db, user.id, "login", "system", detail=f"用户 {user.username} 登录",
                ip_address=request.client.host if request.client else "")
    return TokenResponse(access_token=token, username=user.username,
                         display_name=user.display_name or user.username, role=user.role,
                         must_change_password=user.must_change_password)

@app.get("/api/auth/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)): return current_user

@app.post("/api/auth/change-password")
def change_my_password(body: ChangePasswordRequest, db: Session = Depends(get_db),
                       current_user: User = Depends(get_current_user)):
    if not verify_password(body.old_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="原密码错误")
    current_user.password_hash = hash_password(body.new_password)
    current_user.must_change_password = False
    db.commit()
    write_audit(db, current_user.id, "change_password", "user", current_user.id, "修改密码")
    return {"ok": True}


# ---- Users ----
@app.get("/api/users", response_model=List[UserResponse])
def list_users(db: Session = Depends(get_db), _: User = Depends(require_admin)):
    return db.query(User).order_by(User.created_at.desc()).all()

@app.post("/api/users", response_model=UserResponse)
def create_user(body: UserCreate, db: Session = Depends(get_db), admin_user: User = Depends(require_admin)):
    if db.query(User).filter(User.username == body.username).first():
        raise HTTPException(status_code=400, detail="用户名已存在")
    role = body.role
    if role not in ("admin", "editor", "viewer", "operator"):
        # Allow custom roles from config, but ensure it's not empty
        if not role or not role.strip():
            raise HTTPException(status_code=400, detail="无效角色")
    u = User(username=body.username, password_hash=hash_password(body.password),
             display_name=body.display_name or body.username, role=role,
             must_change_password=True)
    db.add(u); db.commit(); db.refresh(u)
    write_audit(db, admin_user.id, "create_user", "user", u.id, f"创建用户 {u.username}")
    return u

@app.put("/api/users/{user_id}", response_model=UserResponse)
def update_user(user_id: int, body: UserUpdate, db: Session = Depends(get_db),
                admin_user: User = Depends(require_admin)):
    u = db.query(User).filter(User.id == user_id).first()
    if not u: raise HTTPException(status_code=404, detail="用户不存在")
    if body.display_name is not None: u.display_name = body.display_name
    if body.password is not None and body.password != "":
        u.password_hash = hash_password(body.password)
        u.must_change_password = True
    if body.role is not None:
        if not body.role.strip():
            raise HTTPException(status_code=400, detail="无效角色")
        u.role = body.role
    if body.is_active is not None:
        if u.id == admin_user.id and body.is_active == False:
            raise HTTPException(status_code=400, detail="不可禁用自己")
        u.is_active = body.is_active
    if body.must_change_password is not None: u.must_change_password = body.must_change_password
    db.commit(); db.refresh(u)
    write_audit(db, admin_user.id, "update_user", "user", u.id, f"更新用户 {u.username}")
    return u

@app.put("/api/users/{user_id}/reset-password")
def reset_user_password(user_id: int, body: ResetPasswordRequest, db: Session = Depends(get_db),
                        admin_user: User = Depends(require_admin)):
    u = db.query(User).filter(User.id == user_id).first()
    if not u: raise HTTPException(status_code=404, detail="用户不存在")
    u.password_hash = hash_password(body.new_password)
    u.must_change_password = True
    db.commit()
    write_audit(db, admin_user.id, "reset_password", "user", u.id, f"重置用户 {u.username} 密码")
    return {"ok": True}

@app.delete("/api/users/{user_id}")
def delete_user(user_id: int, db: Session = Depends(get_db), admin_user: User = Depends(require_admin)):
    u = db.query(User).filter(User.id == user_id).first()
    if not u: raise HTTPException(status_code=404, detail="用户不存在")
    if u.role == "admin": raise HTTPException(status_code=400, detail="不可删除管理员")
    db.delete(u); db.commit()
    write_audit(db, admin_user.id, "delete_user", "user", user_id, f"删除用户 {u.username}")
    return {"ok": True}


@app.post("/api/users/import")
async def import_users(file: UploadFile = File(...), db: Session = Depends(get_db),
                       admin_user: User = Depends(require_admin)):
    try: import openpyxl
    except ImportError: raise HTTPException(status_code=500, detail="openpyxl 未安装")
    result = {"total": 0, "success": 0, "failed": 0, "errors": []}
    try:
        contents = await file.read(); wb = openpyxl.load_workbook(io.BytesIO(contents)); ws = wb.active
        rows = list(ws.iter_rows(min_row=2, values_only=True)); result["total"] = len(rows)
        for i, row in enumerate(rows, 2):
            try:
                vals = [str(c).strip() if c else "" for c in row]
                uname = vals[0] if len(vals) > 0 else ""
                pwd = vals[1] if len(vals) > 1 else ""
                dname = vals[2] if len(vals) > 2 else ""
                role = vals[3] if len(vals) > 3 else "viewer"
                if not uname: result["failed"] += 1; result["errors"].append(f"第{i}行：用户名为空"); continue
                if not pwd or len(pwd) < 6: result["failed"] += 1; result["errors"].append(f"第{i}行：密码至少6位"); continue
                if db.query(User).filter(User.username == uname).first():
                    result["failed"] += 1; result["errors"].append(f"第{i}行：用户 {uname} 已存在"); continue
                if role not in ("admin", "editor", "viewer", "operator"): role = "viewer"
                u = User(username=uname, password_hash=hash_password(pwd),
                         display_name=dname or uname, role=role, must_change_password=True)
                db.add(u); result["success"] += 1
            except Exception as e: result["failed"] += 1; result["errors"].append(f"第{i}行：{str(e)}")
        db.commit()
    except Exception as e: raise HTTPException(status_code=400, detail=f"解析失败: {str(e)}")
    write_audit(db, admin_user.id, "import", "user", detail=f"导入用户: {result['success']}成功/{result['failed']}失败")
    return result


# ---- Config ----
@app.get("/api/config/{key}")
def get_config(key: str, db: Session = Depends(get_db), _: User = Depends(get_current_user)):
    items = db.query(SystemConfig).filter(SystemConfig.key == key).all()
    return [{"id": i.id, "key": i.key, "value": i.value} for i in items]

@app.post("/api/config/{key}")
def add_config(key: str, body: dict, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    val = body.get("value", "")
    if not val: raise HTTPException(status_code=400, detail="value 不能为空")
    if db.query(SystemConfig).filter(SystemConfig.key == key, SystemConfig.value == val).first():
        raise HTTPException(status_code=400, detail="已存在")
    item = SystemConfig(key=key, value=val)
    db.add(item); db.commit()
    return {"ok": True, "id": item.id}

@app.delete("/api/config/{item_id}")
def delete_config(item_id: int, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    item = db.query(SystemConfig).filter(SystemConfig.id == item_id).first()
    if not item: raise HTTPException(status_code=404, detail="不存在")
    db.delete(item); db.commit()
    return {"ok": True}


# ---- Device Visibility ----
@app.get("/api/devices/{device_id}/visibility")
def get_device_visibility(device_id: int, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    rows = db.query(DeviceVisibility).filter(DeviceVisibility.device_id == device_id).all()
    return [{"user_id": r.user_id} for r in rows]

@app.post("/api/devices/{device_id}/visibility")
def set_device_visibility(device_id: int, body: dict, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    # Clear existing
    db.query(DeviceVisibility).filter(DeviceVisibility.device_id == device_id).delete()
    for uid in body.get("user_ids", []):
        db.add(DeviceVisibility(device_id=device_id, user_id=int(uid)))
    db.commit()
    return {"ok": True}

@app.get("/api/users/{user_id}/devices")
def get_user_devices(user_id: int, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    rows = db.query(DeviceVisibility).filter(DeviceVisibility.user_id == user_id).all()
    return [{"device_id": r.device_id} for r in rows]

@app.post("/api/users/{user_id}/devices")
def set_user_devices(user_id: int, body: dict, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    db.query(DeviceVisibility).filter(DeviceVisibility.user_id == user_id).delete()
    for did in body.get("device_ids", []):
        db.add(DeviceVisibility(user_id=user_id, device_id=int(did)))
    db.commit()
    return {"ok": True}


# ---- Password check ----
@app.post("/api/password/check", response_model=PasswordStrengthResult)
def password_check(body: dict, _: User = Depends(get_current_user)):
    return check_password_strength(body.get("password", ""))


def _first_ip(device: Device) -> str:
    return device.ips[0].address if device.ips else ""

def _first_mac(device: Device) -> str:
    return device.macs[0].address if device.macs else ""

def _sync_ips_macs(device: Device, ips: list, macs: list, db: Session):
    if ips is not None:
        for old in device.ips: db.delete(old)
        for ip in ips: db.add(DeviceIP(device_id=device.id, address=ip.address, label=ip.label))
    if macs is not None:
        for old in device.macs: db.delete(old)
        for mac in macs: db.add(DeviceMAC(device_id=device.id, address=mac.address, label=mac.label))


def _visible_devices_query(db: Session, current_user: User):
    """Return a device query filtered by the current user's role visibility.

    - viewer/editor: only non-network-involved devices
    - every role: only devices up to its max level
    """
    q = db.query(Device)
    if current_user.role in ("viewer", "editor"):
        q = q.filter(Device.is_network_involved == False)
    q = q.filter(Device.device_level.in_(allowed_levels(current_user.role)))
    return q


# ---- Devices ----
@app.get("/api/devices")
def list_devices(keyword: str = Query(""), device_type: str = Query(""),
                 device_level: str = Query(""), network_involved: Optional[bool] = Query(None),
                 page: int = Query(1, ge=1), page_size: int = Query(50, ge=1, le=200),
                 db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    q = _visible_devices_query(db, current_user)
    if keyword:
        kw = f"%{keyword}%"
        ip_dev_ids = select(DeviceIP.device_id).where(DeviceIP.address.contains(kw))
        mac_dev_ids = select(DeviceMAC.device_id).where(DeviceMAC.address.contains(kw))
        acct_dev_ids = select(DeviceAccount.device_id).where(DeviceAccount.username.contains(kw))
        q = q.filter(
            Device.name.contains(kw)
            | Device.device_type.contains(kw)
            | Device.notes.contains(kw)
            | Device.location.contains(kw)
            | Device.id.in_(ip_dev_ids)
            | Device.id.in_(mac_dev_ids)
            | Device.id.in_(acct_dev_ids)
        )
    if device_type:
        q = q.filter(Device.device_type == device_type)
    if device_level:
        if device_level not in LEVEL_NUM:
            raise HTTPException(status_code=400, detail="无效的设备等级")
        q = q.filter(Device.device_level == device_level)
    if network_involved is not None:
        q = q.filter(Device.is_network_involved == network_involved)

    total = q.count()
    devices = (
        q.options(selectinload(Device.ips), selectinload(Device.macs))
        .order_by(Device.updated_at.desc(), Device.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    # One grouped query instead of one account-count query per device.
    device_ids = [d.id for d in devices]
    account_counts = {}
    if device_ids:
        rows = (
            db.query(DeviceAccount.device_id, func.count(DeviceAccount.id))
            .filter(DeviceAccount.device_id.in_(device_ids))
            .group_by(DeviceAccount.device_id)
            .all()
        )
        account_counts = {device_id: count for device_id, count in rows}

    return {"items": [DeviceListItem(
        id=d.id, name=d.name,
        device_type=d.device_type,
        ip_address=_first_ip(d), mac_address=_first_mac(d),
        account_count=account_counts.get(d.id, 0),
        is_network_involved=d.is_network_involved, device_level=d.device_level,
        updated_at=d.updated_at,
    ) for d in devices], "total": total}


@app.get("/api/devices/{device_id}", response_model=DeviceResponse)
def get_device(device_id: int, db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    d = db.query(Device).filter(Device.id == device_id).first()
    if not d: raise HTTPException(status_code=404, detail="设备不存在")
    if current_user.role in ("viewer", "editor") and d.is_network_involved:
        raise HTTPException(status_code=404, detail="设备不存在")
    # Level-based access control (hide as 404 for read)
    check_level_access(d.device_level, current_user, hidden=True)
    return DeviceResponse(
        id=d.id, name=d.name,
        device_type=d.device_type,
        location=d.location, notes=d.notes, is_network_involved=d.is_network_involved, device_level=d.device_level,
        created_at=d.created_at, updated_at=d.updated_at,
        ips=[IPResponse(id=ip.id, address=ip.address, label=ip.label) for ip in d.ips],
        macs=[MACResponse(id=m.id, address=m.address, label=m.label) for m in d.macs],
        accounts=[_account_to_response(a) for a in d.accounts],
    )


@app.post("/api/devices", response_model=DeviceResponse)
def create_device(body: DeviceCreate, request: Request, db: Session = Depends(get_db),
                  current_user: User = Depends(get_current_user)):
    # Level-based creation: role can only create devices up to its max level
    check_level_access(body.device_level or "一级设备", current_user)
    if (body.device_level or "一级设备") not in LEVEL_NUM:
        raise HTTPException(status_code=400, detail="无效的设备等级")
    d = Device(name=body.name, device_type=body.device_type or "其他",
               location=body.location, notes=body.notes, created_by=current_user.id, device_level=body.device_level or "一级设备",
               is_network_involved=body.is_network_involved)
    db.add(d); db.flush()
    for ip in (body.ips or []): db.add(DeviceIP(device_id=d.id, address=ip.address, label=ip.label))
    for mac in (body.macs or []): db.add(DeviceMAC(device_id=d.id, address=mac.address, label=mac.label))
    for ac in body.accounts:
        enc = encrypt_password(ac.password)
        a = DeviceAccount(device_id=d.id, username=ac.username, password_encrypted=enc, notes=ac.notes)
        db.add(a); db.flush()
        db.add(PasswordHistory(account_id=a.id, old_password_hash=enc, old_password=enc, changed_by=current_user.id, reason="初始创建"))
    db.commit(); db.refresh(d)
    ip = request.client.host if request.client else ""
    write_audit(db, current_user.id, "create", "device", d.id, f"创建设备 {d.name}", ip)
    # Build response directly (not via get_device) so the creator sees it even if
    # network-involved devices are hidden from their role afterwards.
    return DeviceResponse(
        id=d.id, name=d.name,
        device_type=d.device_type,
        location=d.location, notes=d.notes, is_network_involved=d.is_network_involved, device_level=d.device_level,
        created_at=d.created_at, updated_at=d.updated_at,
        ips=[IPResponse(id=ip.id, address=ip.address, label=ip.label) for ip in d.ips],
        macs=[MACResponse(id=m.id, address=m.address, label=m.label) for m in d.macs],
        accounts=[_account_to_response(a) for a in d.accounts],
    )


@app.put("/api/devices/{device_id}", response_model=DeviceResponse)
def update_device(device_id: int, body: DeviceUpdate, request: Request,
                  db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    d = db.query(Device).filter(Device.id == device_id).first()
    if not d: raise HTTPException(status_code=404, detail="设备不存在")
    if current_user.role in ("viewer", "editor") and d.is_network_involved:
        raise HTTPException(status_code=404, detail="设备不存在")
    # Level-based edit: role can only edit devices up to its max level
    check_level_access(d.device_level, current_user)
    if body.device_level is not None:
        # Upgrading level is also limited by role
        check_level_access(body.device_level, current_user)
        if body.device_level not in LEVEL_NUM:
            raise HTTPException(status_code=400, detail="无效的设备等级")
    if body.name is not None: d.name = body.name
    if body.device_type is not None:
        d.device_type = body.device_type
    if body.location is not None: d.location = body.location
    if body.notes is not None: d.notes = body.notes
    if body.is_network_involved is not None: d.is_network_involved = body.is_network_involved
    if body.device_level is not None: d.device_level = body.device_level
    
    _sync_ips_macs(d, body.ips, body.macs, db)
    d.updated_at = beijing_now()
    db.commit(); db.refresh(d)
    ip = request.client.host if request.client else ""
    write_audit(db, current_user.id, "update", "device", d.id, f"更新设备 {d.name}", ip)
    return get_device(d.id, db, current_user)


@app.delete("/api/devices/{device_id}")
def delete_device(device_id: int, request: Request, db: Session = Depends(get_db),
                  current_user: User = Depends(get_current_user)):
    d = db.query(Device).filter(Device.id == device_id).first()
    if not d: raise HTTPException(status_code=404, detail="设备不存在")
    if current_user.role in ("viewer", "editor") and d.is_network_involved:
        raise HTTPException(status_code=404, detail="设备不存在")
    # Level-based delete: role can only delete devices up to its max level
    check_level_access(d.device_level, current_user)
    name = d.name; db.delete(d); db.commit()
    ip = request.client.host if request.client else ""
    write_audit(db, current_user.id, "delete", "device", device_id, f"删除设备 {name}", ip)
    return {"ok": True}


# ---- Accounts ----
def _check_account_device_access(a: DeviceAccount, db: Session, current_user: User):
    """Resolve account's device and enforce level/network access."""
    dev = db.query(Device).filter(Device.id == a.device_id).first()
    if not dev: raise HTTPException(status_code=404, detail="账号不存在")
    if current_user.role in ("viewer", "editor") and dev.is_network_involved:
        raise HTTPException(status_code=404, detail="账号不存在")
    check_level_access(dev.device_level, current_user)
    return dev


@app.post("/api/devices/{device_id}/accounts", response_model=DeviceAccountResponse)
def add_account(device_id: int, body: DeviceAccountCreate, request: Request,
                db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    dev = db.query(Device).filter(Device.id == device_id).first()
    if not dev: raise HTTPException(status_code=404, detail="设备不存在")
    if current_user.role in ("viewer", "editor") and dev.is_network_involved:
        raise HTTPException(status_code=404, detail="设备不存在")
    check_level_access(dev.device_level, current_user)
    enc = encrypt_password(body.password)
    a = DeviceAccount(device_id=device_id, username=body.username, password_encrypted=enc, notes=body.notes)
    db.add(a); db.flush()
    db.add(PasswordHistory(account_id=a.id, old_password_hash=enc, old_password=enc, changed_by=current_user.id, reason="新增账号"))
    db.commit(); db.refresh(a)
    write_audit(db, current_user.id, "create", "account", a.id,
                f"为设备 {dev.name} 添加账号 {body.username}",
                request.client.host if request.client else "")
    return _account_to_response(a)


@app.put("/api/accounts/{account_id}", response_model=DeviceAccountResponse)
def update_account_password(account_id: int, body: DeviceAccountCreate, request: Request,
                            db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    a = db.query(DeviceAccount).filter(DeviceAccount.id == account_id).first()
    if not a: raise HTTPException(status_code=404, detail="账号不存在")
    _check_account_device_access(a, db, current_user)
    old_enc = a.password_encrypted
    a.password_encrypted = encrypt_password(body.password)
    a.notes = body.notes if body.notes else a.notes
    a.updated_at = beijing_now()
    db.add(PasswordHistory(account_id=a.id, old_password_hash=old_enc, old_password=old_enc, changed_by=current_user.id,
           reason=body.notes or "密码变更"))
    db.commit(); db.refresh(a)
    write_audit(db, current_user.id, "update", "account", a.id,
                f"修改账号 {a.username} 密码", request.client.host if request.client else "")
    return _account_to_response(a)


@app.delete("/api/accounts/{account_id}")
def delete_account(account_id: int, request: Request, db: Session = Depends(get_db),
                   current_user: User = Depends(get_current_user)):
    a = db.query(DeviceAccount).filter(DeviceAccount.id == account_id).first()
    if not a: raise HTTPException(status_code=404, detail="账号不存在")
    _check_account_device_access(a, db, current_user)
    db.delete(a); db.commit()
    write_audit(db, current_user.id, "delete", "account", account_id,
                f"删除账号 {a.username}", request.client.host if request.client else "")
    return {"ok": True}


# ---- Device Files ----
def _file_to_response(f: DeviceFile, db: Session) -> DeviceFileResponse:
    u = db.query(User).filter(User.id == f.upload_by).first()
    return DeviceFileResponse(
        id=f.id, device_id=f.device_id,
        original_filename=f.original_filename, file_size=f.file_size,
        file_type=f.file_type,
        upload_by_name=u.display_name or u.username if u else "",
        created_at=f.created_at,
    )


def _check_file_device_access(device_id: int, db: Session, current_user: User, write_required: bool = False):
    """Check device access; raise HTTPException if not allowed."""
    dev = db.query(Device).filter(Device.id == device_id).first()
    if not dev:
        raise HTTPException(status_code=404, detail="设备不存在")
    if current_user.role in ("viewer", "editor") and dev.is_network_involved:
        raise HTTPException(status_code=404, detail="设备不存在")
    # Level-based access control
    check_level_access(dev.device_level, current_user, hidden=not write_required)
    if write_required:
        # Level-based write access is enforced by check_level_access above
        pass
    return dev


@app.get("/api/devices/{device_id}/files", response_model=List[DeviceFileResponse])
def list_device_files(device_id: int, db: Session = Depends(get_db),
                      current_user: User = Depends(get_current_user)):
    _check_file_device_access(device_id, db, current_user)
    files = db.query(DeviceFile).filter(DeviceFile.device_id == device_id)\
              .order_by(DeviceFile.created_at.desc()).all()
    return [_file_to_response(f, db) for f in files]


@app.post("/api/devices/{device_id}/files", response_model=DeviceFileUploadResult)
async def upload_device_files(device_id: int, files: List[UploadFile] = File(...),
                               db: Session = Depends(get_db),
                               current_user: User = Depends(get_current_user)):
    _check_file_device_access(device_id, db, current_user, write_required=True)
    result = DeviceFileUploadResult(success=0, failed=0, errors=[])
    device_dir = os.path.join(UPLOAD_DIR, str(device_id))
    os.makedirs(device_dir, exist_ok=True)
    for file in files:
        try:
            # Validate extension
            ext = os.path.splitext(file.filename or "")[1].lower()
            if ext not in ALLOWED_EXTENSIONS:
                result.failed += 1
                result.errors.append(f"{file.filename}: 不支持的文件类型 {ext}")
                continue
            # Read and validate size
            contents = await file.read()
            if len(contents) > MAX_UPLOAD_SIZE:
                result.failed += 1
                result.errors.append(f"{file.filename}: 文件超过 100MB")
                continue
            # Sanitize filename and save
            safe_name = re.sub(r'[\\/:*?"<>|]', '_', file.filename or "unnamed")
            stored_name = f"{uuid.uuid4().hex}_{safe_name}"
            dest = os.path.join(device_dir, stored_name)
            with open(dest, "wb") as f:
                f.write(contents)
            # Create DB record
            df = DeviceFile(
                device_id=device_id,
                filename=stored_name,
                original_filename=safe_name,
                file_size=len(contents),
                file_type=ext.lstrip('.'),
                upload_by=current_user.id,
            )
            db.add(df)
            result.success += 1
        except Exception as e:
            result.failed += 1
            result.errors.append(f"{file.filename}: {str(e)}")
    db.commit()
    if result.success > 0:
        write_audit(db, current_user.id, "upload", "file", device_id,
                    f"上传 {result.success} 个文件")
    return result


@app.get("/api/files/{file_id}/download")
def download_file(file_id: int, db: Session = Depends(get_db),
                  current_user: User = Depends(get_current_user)):
    f = db.query(DeviceFile).filter(DeviceFile.id == file_id).first()
    if not f: raise HTTPException(status_code=404, detail="文件不存在")
    _check_file_device_access(f.device_id, db, current_user)
    dest = os.path.join(UPLOAD_DIR, str(f.device_id), f.filename)
    if not os.path.exists(dest): raise HTTPException(status_code=404, detail="文件数据不存在")
    # Determine MIME type
    mime_map = {
        'pdf': 'application/pdf',
        'doc': 'application/msword',
        'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls': 'application/vnd.ms-excel',
        'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'ppt': 'application/vnd.ms-powerpoint',
        'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'txt': 'text/plain',
        'csv': 'text/csv',
        'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg',
        'gif': 'image/gif', 'bmp': 'image/bmp', 'webp': 'image/webp',
        'svg': 'image/svg+xml', 'ico': 'image/x-icon',
        'tif': 'image/tiff', 'tiff': 'image/tiff',
        'zip': 'application/zip',
        'rar': 'application/vnd.rar',
        '7z': 'application/x-7z-compressed',
        'tar': 'application/x-tar',
        'gz': 'application/gzip',
        'tgz': 'application/gzip',
        'bz2': 'application/x-bzip2',
        'xz': 'application/x-xz',
    }
    media_type = mime_map.get(f.file_type, 'application/octet-stream')
    return FileResponse(dest, filename=f.original_filename, media_type=media_type)


@app.delete("/api/files/{file_id}")
def delete_file(file_id: int, request: Request, db: Session = Depends(get_db),
                current_user: User = Depends(get_current_user)):
    f = db.query(DeviceFile).filter(DeviceFile.id == file_id).first()
    if not f: raise HTTPException(status_code=404, detail="文件不存在")
    _check_file_device_access(f.device_id, db, current_user, write_required=True)
    # Remove from disk
    dest = os.path.join(UPLOAD_DIR, str(f.device_id), f.filename)
    if os.path.exists(dest):
        os.remove(dest)
    # Remove from DB
    db.delete(f); db.commit()
    write_audit(db, current_user.id, "delete", "file", file_id,
                f"删除文件 {f.original_filename}")
    # Clean empty device directory
    device_dir = os.path.join(UPLOAD_DIR, str(f.device_id))
    try:
        if os.path.exists(device_dir) and not os.listdir(device_dir):
            os.rmdir(device_dir)
    except Exception:
        pass
    return {"ok": True}


# ---- Password History ----
def _pw_hist_to_response(h: PasswordHistory, db: Session) -> PasswordHistoryResponse:
    u = db.query(User).filter(User.id == h.changed_by).first()
    a = db.query(DeviceAccount).filter(DeviceAccount.id == h.account_id).first()
    dev = db.query(Device).filter(Device.id == a.device_id).first() if a else None
    return PasswordHistoryResponse(
        id=h.id, account_id=h.account_id, changed_by=h.changed_by,
        changed_by_name=u.display_name or u.username if u else "未知",
        changed_at=h.changed_at, reason=h.reason,
        account_name=a.username if a else "",
        device_name=dev.name if dev else "",
    )


@app.get("/api/accounts/{account_id}/password", response_model=SecretResponse)
def reveal_account_password(account_id: int, request: Request, db: Session = Depends(get_db),
                            current_user: User = Depends(require_secret_access)):
    """Decrypt one device password only after role and device-level checks succeed."""
    account = db.query(DeviceAccount).filter(DeviceAccount.id == account_id).first()
    if not account:
        raise HTTPException(status_code=404, detail="账号不存在")
    _check_account_device_access(account, db, current_user)
    try:
        password = decrypt_password(account.password_encrypted)
    except Exception:
        raise HTTPException(status_code=500, detail="密码解密失败")
    write_audit(db, current_user.id, "reveal_password", "account", account.id,
                f"查看设备账号 {account.username} 的密码", request.client.host if request.client else "")
    return SecretResponse(password=password)


@app.get("/api/password-history/{history_id}/password", response_model=SecretResponse)
def reveal_history_password(history_id: int, request: Request, db: Session = Depends(get_db),
                            current_user: User = Depends(require_secret_access)):
    """Decrypt a historical password only for an authorized secret viewer."""
    history = db.query(PasswordHistory).filter(PasswordHistory.id == history_id).first()
    if not history:
        raise HTTPException(status_code=404, detail="密码历史不存在")
    account = db.query(DeviceAccount).filter(DeviceAccount.id == history.account_id).first()
    if not account:
        raise HTTPException(status_code=404, detail="账号不存在")
    _check_account_device_access(account, db, current_user)
    try:
        password = decrypt_password(history.old_password)
    except Exception:
        raise HTTPException(status_code=500, detail="历史密码解密失败")
    write_audit(db, current_user.id, "reveal_password_history", "password_history", history.id,
                f"查看设备账号 {account.username} 的历史密码", request.client.host if request.client else "")
    return SecretResponse(password=password)

@app.get("/api/accounts/{account_id}/history", response_model=List[PasswordHistoryResponse])
def get_password_history(account_id: int, db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    acct = db.query(DeviceAccount).filter(DeviceAccount.id == account_id).first()
    if not acct: raise HTTPException(status_code=404, detail="账号不存在")
    dev = db.query(Device).filter(Device.id == acct.device_id).first()
    if dev and current_user.role in ("viewer", "editor") and dev.is_network_involved:
        raise HTTPException(status_code=404, detail="账号不存在")
    if dev:
        check_level_access(dev.device_level, current_user, hidden=True)
    history = db.query(PasswordHistory).filter(PasswordHistory.account_id == account_id)\
               .order_by(PasswordHistory.changed_at.desc()).all()
    return [_pw_hist_to_response(h, db) for h in history]

@app.get("/api/password-history", response_model=List[PasswordHistoryResponse])
def list_all_password_history(device_id: int = Query(None), start_date: str = Query(""),
                              end_date: str = Query(""), page: int = Query(1, ge=1),
                              page_size: int = Query(50, ge=1, le=200),
                              response: Response = None,
                              db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    q = db.query(PasswordHistory)
    # Filter by device visibility + level for viewer/editor
    if current_user.role in ("viewer", "editor"):
        vis_dev = select(Device.id).where(Device.is_network_involved == False)
        vis_acc = select(DeviceAccount.id).where(DeviceAccount.device_id.in_(vis_dev))
        q = q.filter(PasswordHistory.account_id.in_(vis_acc))
    # Level-based filtering: role can only see history of devices up to its max level
    lvl_dev = select(Device.id).where(Device.device_level.in_(allowed_levels(current_user.role)))
    lvl_acc = select(DeviceAccount.id).where(DeviceAccount.device_id.in_(lvl_dev))
    q = q.filter(PasswordHistory.account_id.in_(lvl_acc))
    if device_id:
        subq = select(DeviceAccount.id).where(DeviceAccount.device_id == device_id)
        q = q.filter(PasswordHistory.account_id.in_(subq))
    if start_date:
        try: q = q.filter(PasswordHistory.changed_at >= datetime.fromisoformat(start_date))
        except ValueError: pass
    if end_date:
        try: q = q.filter(PasswordHistory.changed_at <= datetime.fromisoformat(end_date))
        except ValueError: pass
    history = q.order_by(PasswordHistory.changed_at.desc()).offset((page - 1) * page_size).limit(page_size).all()
    if response is not None:
        response.headers["X-Total-Count"] = str(q.count())
    return [_pw_hist_to_response(h, db) for h in history]


# ---- Audit Logs ----
def _audit_logs_query(db: Session, action: str, user_id: Optional[int],
                      username: str, start_date: str, end_date: str):
    q = db.query(AuditLog)
    if action:
        q = q.filter(AuditLog.action == action)
    if user_id:
        q = q.filter(AuditLog.user_id == user_id)
    if username:
        sub = select(User.id).where(User.username.contains(username))
        q = q.filter(AuditLog.user_id.in_(sub))
    if start_date:
        try: q = q.filter(AuditLog.created_at >= datetime.fromisoformat(start_date))
        except ValueError: pass
    if end_date:
        try: q = q.filter(AuditLog.created_at <= datetime.fromisoformat(end_date))
        except ValueError: pass
    return q


@app.get("/api/audit-logs", response_model=List[AuditLogResponse])
def list_audit_logs(action: str = Query(""), user_id: int = Query(None), username: str = Query(""),
                    start_date: str = Query(""), end_date: str = Query(""),
                    page: int = Query(1, ge=1), page_size: int = Query(50, ge=1, le=200),
                    response: Response = None,
                    db: Session = Depends(get_db), _: User = Depends(require_admin)):
    q = _audit_logs_query(db, action, user_id, username, start_date, end_date)
    total = q.count()
    logs = q.order_by(AuditLog.created_at.desc()).offset((page - 1) * page_size).limit(page_size).all()
    if response is not None:
        response.headers["X-Total-Count"] = str(total)
    return [AuditLogResponse(id=l.id, username=l.user.username if l.user else "",
            action=l.action, target_type=l.target_type, target_id=l.target_id,
            detail=l.detail, ip_address=l.ip_address, created_at=l.created_at) for l in logs]


@app.get("/api/audit-logs/export")
def export_audit_logs(action: str = Query(""), user_id: int = Query(None), username: str = Query(""),
                      start_date: str = Query(""), end_date: str = Query(""),
                      max_rows: int = Query(10000, ge=1, le=50000),
                      db: Session = Depends(get_db), admin_user: User = Depends(require_admin)):
    """Export filtered audit logs as UTF-8 CSV (Excel friendly with BOM)."""
    logs = (
        _audit_logs_query(db, action, user_id, username, start_date, end_date)
        .order_by(AuditLog.created_at.desc())
        .limit(max_rows)
        .all()
    )
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["时间", "用户", "操作", "对象", "对象ID", "详情", "IP"])
    for l in logs:
        writer.writerow([
            l.created_at.strftime("%Y-%m-%d %H:%M:%S") if l.created_at else "",
            l.user.username if l.user else "",
            l.action,
            l.target_type,
            l.target_id if l.target_id is not None else "",
            l.detail,
            l.ip_address,
        ])
    content = ("\ufeff" + buf.getvalue()).encode("utf-8")
    write_audit(db, admin_user.id, "export", "audit_log", detail=f"导出审计日志 {len(logs)} 条")
    filename = "audit_logs_" + beijing_now().strftime("%Y%m%d_%H%M%S") + ".csv"
    return StreamingResponse(
        io.BytesIO(content),
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )


# ---- Export ----
@app.post("/api/export")
def export_devices(body: ExportRequest, request: Request, db: Session = Depends(get_db),
                   current_user: User = Depends(require_secret_access)):
    try: import openpyxl; from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
    except ImportError: raise HTTPException(status_code=500, detail="openpyxl 未安装")
    try:
        q = _visible_devices_query(db, current_user)
        if body.device_ids: q = q.filter(Device.id.in_(body.device_ids))
        devices = q.order_by(Device.name).all()
        wb = openpyxl.Workbook(); ws = wb.active; ws.title = "密码列表"
        hf = Font(bold=True, color="FFFFFF", size=11)
        hfill = PatternFill(start_color="4472C4", end_color="4472C4", fill_type="solid")
        ha = Alignment(horizontal="center", vertical="center")
        tb = Border(left=Side(style="thin"), right=Side(style="thin"), top=Side(style="thin"), bottom=Side(style="thin"))
        headers = ["名称", "类型", "IP", "MAC", "位置", "涉网", "分级", "账号", "密码", "备注", "更新时间"]
        for col, h in enumerate(headers, 1):
            c = ws.cell(row=1, column=col, value=h); c.font = hf; c.fill = hfill; c.alignment = ha; c.border = tb
        row = 2
        for dev in devices:
            accounts = db.query(DeviceAccount).filter(DeviceAccount.device_id == dev.id).all()
            dt = dev.device_type
            ts = dev.updated_at.strftime("%Y-%m-%d %H:%M") if dev.updated_at else ""
            ips_str = ", ".join(ip.address for ip in dev.ips)
            macs_str = ", ".join(m.address for m in dev.macs)
            if not accounts:
                for col, val in enumerate([dev.name, dt, ips_str, macs_str, dev.location, "是" if dev.is_network_involved else "否", dev.device_level, "", "", dev.notes, ts], 1):
                    ws.cell(row=row, column=col, value=val).border = tb
                row += 1
            else:
                for ac in accounts:
                    pwd = decrypt_password(ac.password_encrypted)
                    for col, val in enumerate([dev.name, dt, ips_str, macs_str, dev.location, "是" if dev.is_network_involved else "否", dev.device_level, ac.username, pwd, ac.notes or dev.notes, ts], 1):
                        ws.cell(row=row, column=col, value=val).border = tb
                    row += 1
        for i, w in enumerate([20, 12, 22, 22, 16, 6, 8, 14, 18, 30, 18], 1):
            ws.column_dimensions[openpyxl.utils.get_column_letter(i)].width = w
        output = io.BytesIO(); wb.save(output); output.seek(0)
        write_audit(db, current_user.id, "export", "device", detail=f"导出 {len(devices)} 个设备")
        return StreamingResponse(output,
            media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            headers={"Content-Disposition": "attachment; filename=device_list_" + datetime.now().strftime('%Y%m%d_%H%M%S') + ".xlsx"})
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"导出失败: {str(e)}")


@app.post("/api/export/all")
def export_all(db: Session = Depends(get_db), current_user: User = Depends(require_admin)):
    try: import openpyxl; from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
    except ImportError: raise HTTPException(status_code=500, detail="openpyxl 未安装")
    try:
        wb = openpyxl.Workbook()
        hf = Font(bold=True, color="FFFFFF", size=11)
        hfill = PatternFill(start_color="4472C4", end_color="4472C4", fill_type="solid")
        ha = Alignment(horizontal="center", vertical="center")
        tb = Border(left=Side(style="thin"), right=Side(style="thin"), top=Side(style="thin"), bottom=Side(style="thin"))

        # Sheet 1: 密码列表
        ws1 = wb.active; ws1.title = "密码列表"
        headers1 = ["名称", "类型", "IP", "MAC", "位置", "涉网", "分级", "账号", "密码", "备注", "更新时间"]
        for col, h in enumerate(headers1, 1):
            c = ws1.cell(row=1, column=col, value=h); c.font = hf; c.fill = hfill; c.alignment = ha; c.border = tb
        row = 2
        devices = db.query(Device).order_by(Device.name).all()
        for dev in devices:
            accounts = db.query(DeviceAccount).filter(DeviceAccount.device_id == dev.id).all()
            ips_str = ", ".join(ip.address for ip in dev.ips)
            macs_str = ", ".join(m.address for m in dev.macs)
            ts = dev.updated_at.strftime("%Y-%m-%d %H:%M") if dev.updated_at else ""
            if not accounts:
                for col, val in enumerate([dev.name, dev.device_type, ips_str, macs_str, dev.location, "是" if dev.is_network_involved else "否", dev.device_level, "", "", dev.notes, ts], 1):
                    ws1.cell(row=row, column=col, value=val).border = tb
                row += 1
            else:
                for ac in accounts:
                    pwd = decrypt_password(ac.password_encrypted)
                    for col, val in enumerate([dev.name, dev.device_type, ips_str, macs_str, dev.location, "是" if dev.is_network_involved else "否", dev.device_level, ac.username, pwd, ac.notes or dev.notes, ts], 1):
                        ws1.cell(row=row, column=col, value=val).border = tb
                    row += 1
        for i, w in enumerate([20, 12, 22, 22, 16, 6, 8, 14, 18, 30, 18], 1):
            ws1.column_dimensions[openpyxl.utils.get_column_letter(i)].width = w

        # Sheet 2: 用户列表
        ws2 = wb.create_sheet("用户列表")
        headers2 = ["用户名", "显示名", "角色", "状态", "下次改密", "创建时间"]
        for col, h in enumerate(headers2, 1):
            c = ws2.cell(row=1, column=col, value=h); c.font = hf; c.fill = hfill; c.alignment = ha; c.border = tb
        users = db.query(User).order_by(User.username).all()
        for r, u in enumerate(users, 2):
            vals = [u.username, u.display_name, u.role,
                    "正常" if u.is_active else "禁用",
                    "是" if u.must_change_password else "否",
                    u.created_at.strftime("%Y-%m-%d %H:%M") if u.created_at else ""]
            for col, val in enumerate(vals, 1):
                ws2.cell(row=r, column=col, value=val).border = tb
        for i, w in enumerate([16, 16, 12, 8, 10, 18], 1):
            ws2.column_dimensions[openpyxl.utils.get_column_letter(i)].width = w

        output = io.BytesIO(); wb.save(output); output.seek(0)
        write_audit(db, current_user.id, "export", "all", detail="导出全部数据")
        return StreamingResponse(output,
            media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            headers={"Content-Disposition": "attachment; filename=export_all_" + beijing_now().strftime('%Y%m%d_%H%M%S') + ".xlsx"})
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"导出失败: {str(e)}")


# ---- Import ----
@app.post("/api/import/xlsx", response_model=BatchImportResult)
async def import_devices_xlsx(request: Request, file: UploadFile = File(...),
                              db: Session = Depends(get_db), current_user: User = Depends(require_write)):
    try: import openpyxl
    except ImportError: raise HTTPException(status_code=500, detail="openpyxl 未安装")
    result = BatchImportResult(total=0, success=0, failed=0, errors=[])
    try:
        contents = await file.read(); wb = openpyxl.load_workbook(io.BytesIO(contents)); ws = wb.active
        rows = list(ws.iter_rows(min_row=2, values_only=True)); result.total = len(rows)
        for i, row in enumerate(rows, 2):
            try:
                vals = [str(c).strip() if c else "" for c in row]
                name = vals[0] if len(vals) > 0 else ""
                dtype = vals[1] if len(vals) > 1 else "其他"
                ips_raw = vals[2] if len(vals) > 2 else ""
                macs_raw = vals[3] if len(vals) > 3 else ""
                loc = vals[4] if len(vals) > 4 else ""
                is_net = vals[5] if len(vals) > 5 else "否"
                dev_lv = vals[6] if len(vals) > 6 else "一级设备"
                uname = vals[7] if len(vals) > 7 else ""
                pwd = vals[8] if len(vals) > 8 else ""
                notes = vals[9] if len(vals) > 9 else ""
                if not name: result.failed += 1; result.errors.append(f"第{i}行：名称为空"); continue
                # Level check: role cannot import devices above its max level
                if device_level_num(dev_lv or "一级设备") > role_max_level(current_user.role):
                    result.failed += 1; result.errors.append(f"第{i}行：超出角色可创建等级"); continue
                dev = db.query(Device).filter(Device.name == name).first()
                if not dev:
                    dev = Device(name=name, device_type=dtype or "其他", location=loc, notes=notes,
                                 is_network_involved=(is_net in ("是", "true", "True", "1", "yes")), device_level=dev_lv or "一级设备")
                    db.add(dev); db.flush()
                for ip_addr in [x.strip() for x in ips_raw.split(",") if x.strip()]:
                    if not db.query(DeviceIP).filter(DeviceIP.device_id == dev.id, DeviceIP.address == ip_addr).first():
                        db.add(DeviceIP(device_id=dev.id, address=ip_addr))
                for mac_addr in [x.strip() for x in macs_raw.split(",") if x.strip()]:
                    if not db.query(DeviceMAC).filter(DeviceMAC.device_id == dev.id, DeviceMAC.address == mac_addr).first():
                        db.add(DeviceMAC(device_id=dev.id, address=mac_addr))
                if uname and pwd:
                    a = DeviceAccount(device_id=dev.id, username=uname, password_encrypted=encrypt_password(pwd), notes=notes)
                    db.add(a); db.flush()
                    db.add(PasswordHistory(account_id=a.id, old_password_hash=a.password_encrypted, old_password=a.password_encrypted,
                           changed_by=current_user.id, reason="批量导入"))
                result.success += 1
            except Exception as e: result.failed += 1; result.errors.append(f"第{i}行：{str(e)}")
        db.commit()
    except Exception as e: raise HTTPException(status_code=400, detail=f"解析失败: {str(e)}")
    write_audit(db, current_user.id, "import", "device",
                detail=f"导入: {result.total}条, 成功{result.success}, 失败{result.failed}",
                ip_address=request.client.host if request.client else "")
    return result

@app.get("/api/import/template")
def download_import_template(_: User = Depends(get_current_user)):
    try: import openpyxl
    except ImportError: raise HTTPException(status_code=500, detail="openpyxl 未安装")
    wb = openpyxl.Workbook(); ws = wb.active; ws.title = "导入模板"
    headers = ["名称*", "类型", "IP(逗号分隔)", "MAC(逗号分隔)", "位置", "涉网(是/否)", "分级", "账号", "密码", "备注"]
    for col, h in enumerate(headers, 1): ws.cell(row=1, column=col, value=h)
    example = ["核心交换机-01", "交换机", "192.168.1.1,10.0.0.1", "AA:BB:CC:DD:EE:FF", "机房A", "否", "一级设备", "admin", "password123", "核心设备"]
    for col, val in enumerate(example, 1): ws.cell(row=2, column=col, value=val)
    output = io.BytesIO(); wb.save(output); output.seek(0)
    return StreamingResponse(output, media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                             headers={"Content-Disposition": "attachment; filename=import_template.xlsx"})


# ---- Backups ----
def perform_backup():
    db_path = os.path.join(BASE_DIR, "device_manager.db")
    if not os.path.exists(db_path): return
    ts = datetime.now().strftime('%Y%m%d_%H%M%S')
    dest = os.path.join(BACKUP_DIR, f"backup_{ts}.db")
    # Use SQLite's online backup API for a consistent snapshot (safe under concurrent writes).
    try:
        import sqlite3
        src = sqlite3.connect(db_path)
        try:
            dst = sqlite3.connect(dest)
            try:
                src.backup(dst)
            finally:
                dst.close()
        finally:
            src.close()
    except Exception:
        shutil.copy2(db_path, dest)
    # Also backup uploads directory if it exists and has content
    if os.path.exists(UPLOAD_DIR) and os.listdir(UPLOAD_DIR):
        uploads_backup = os.path.join(BACKUP_DIR, f"uploads_{ts}.zip")
        shutil.make_archive(uploads_backup.replace('.zip', ''), 'zip', UPLOAD_DIR)
    # Clean old backups
    for prefix in ["backup_", "uploads_"]:
        ext = ".db" if prefix == "backup_" else ".zip"
        old_files = sorted([f for f in os.listdir(BACKUP_DIR) if f.startswith(prefix) and f.endswith(ext)], reverse=True)
        for old in old_files[30:]:
            os.remove(os.path.join(BACKUP_DIR, old))


def _is_sqlite_file(contents: bytes) -> bool:
    """Basic SQLite file validation via magic header."""
    return len(contents) >= 16 and contents[:16] == b"SQLite format 3\x00"


def _restore_database_from(source_path: str) -> None:
    """Replace the live database with ``source_path`` via SQLite's online backup API.

    The app runs in WAL mode. Overwriting device_manager.db while connections
    are open leaves the old -wal/-shm next to the restored file; on the next
    start SQLite replays that WAL and silently rolls the data back. Copying
    through the backup API writes consistently into the current database/WAL,
    so the restored content survives a restart.
    """
    import sqlite3
    dest_path = os.path.join(BASE_DIR, "device_manager.db")
    src = sqlite3.connect(f"file:{source_path}?mode=ro", uri=True)
    try:
        dst = sqlite3.connect(dest_path, timeout=30)
        try:
            src.backup(dst)
        finally:
            dst.close()
    finally:
        src.close()
    engine.dispose()


def _restore_uploads_from_backup(ts: str):
    """Restore uploads from a backup zip matching the given timestamp."""
    uploads_zip = os.path.join(BACKUP_DIR, f"uploads_{ts}.zip")
    if os.path.exists(uploads_zip):
        # Clear current uploads
        if os.path.exists(UPLOAD_DIR):
            shutil.rmtree(UPLOAD_DIR)
        # Extract backup
        shutil.unpack_archive(uploads_zip, UPLOAD_DIR)

@app.get("/api/backups", response_model=List[BackupInfo])
def list_backups(_: User = Depends(require_admin)):
    return [BackupInfo(filename=f, size_bytes=os.path.getsize(os.path.join(BACKUP_DIR, f)),
            created_at=f.replace("backup_", "").replace(".db", ""))
            for f in sorted(os.listdir(BACKUP_DIR), reverse=True) if f.endswith(".db")]

@app.post("/api/backups")
def create_backup(_: User = Depends(require_admin)): perform_backup(); return {"ok": True}

@app.get("/api/backups/download/{filename}")
def download_backup(filename: str, _: User = Depends(require_admin)):
    filename = os.path.basename(filename)
    bp = os.path.join(BACKUP_DIR, filename)
    if not filename.endswith(".db") or not os.path.exists(bp):
        raise HTTPException(status_code=404, detail="备份不存在")
    return FileResponse(bp, filename=filename, media_type="application/octet-stream")

@app.post("/api/backups/restore")
async def restore_upload(file: UploadFile = File(...), db: Session = Depends(get_db), _: User = Depends(require_admin)):
    """Manual restore from uploaded .db file"""
    contents = await file.read()
    if not _is_sqlite_file(contents):
        raise HTTPException(status_code=400, detail="无效的备份文件：不是有效的 SQLite 数据库")
    perform_backup()  # auto-backup current state first
    tmp_path = os.path.join(BACKUP_DIR, f".restore_upload_{uuid.uuid4().hex}.db")
    try:
        with open(tmp_path, "wb") as f:
            f.write(contents)
        _restore_database_from(tmp_path)
    finally:
        try:
            os.remove(tmp_path)
        except OSError:
            pass
    Base.metadata.create_all(bind=engine)
    return {"ok": True, "message": "备份已还原，请重启服务以生效"}

# ---- Full migration package: database + encryption key + uploads ----
MIGRATION_FORMAT = "device-manager-migration"


@app.get("/api/backups/migration/export")
def export_migration_package(background_tasks: BackgroundTasks, _: User = Depends(require_admin)):
    """Download a complete migration package that also carries the encryption key."""
    import sqlite3, zipfile
    db_path = os.path.join(BASE_DIR, "device_manager.db")
    if not os.path.exists(db_path):
        raise HTTPException(status_code=404, detail="数据库不存在")
    # Same precedence as auth._load_or_create_secret_key (env var first, then secret.key).
    key = os.environ.get("DM_SECRET_KEY", "").strip()
    if not key:
        try:
            with open(os.path.join(BASE_DIR, "secret.key"), "r", encoding="utf-8") as f:
                key = f.read().strip()
        except OSError:
            key = ""
    if not key:
        raise HTTPException(status_code=500, detail="找不到加密密钥 secret.key，无法导出迁移包")
    os.makedirs(BACKUP_DIR, exist_ok=True)
    tmp_dir = os.path.join(BACKUP_DIR, f".migration_{uuid.uuid4().hex}")
    os.makedirs(tmp_dir, exist_ok=True)
    snap_path = os.path.join(tmp_dir, "device_manager.db")
    out_name = f"DeviceManager-migration-{datetime.now().strftime('%Y%m%d_%H%M%S')}.zip"
    out_path = os.path.join(tmp_dir, out_name)
    try:
        src = sqlite3.connect(db_path, timeout=30)
        dst = sqlite3.connect(snap_path)
        try:
            src.backup(dst)
        finally:
            dst.close()
            src.close()
        with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as zf:
            zf.write(snap_path, "device_manager.db")
            zf.writestr("secret.key", key + "\n")
            manifest = {"type": MIGRATION_FORMAT, "version": APP_VERSION,
                        "created_at": datetime.now().strftime("%Y-%m-%d %H:%M:%S")}
            zf.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False))
            if os.path.isdir(UPLOAD_DIR):
                for root, _, files_ in os.walk(UPLOAD_DIR):
                    for name in files_:
                        full = os.path.join(root, name)
                        arc = "uploads/" + os.path.relpath(full, UPLOAD_DIR).replace("\\", "/")
                        zf.write(full, arc)
    except Exception:
        shutil.rmtree(tmp_dir, ignore_errors=True)
        raise
    background_tasks.add_task(shutil.rmtree, tmp_dir, True)
    return FileResponse(out_path, filename=out_name, media_type="application/zip")


@app.post("/api/backups/migration/import")
async def import_migration_package(file: UploadFile = File(...), _: User = Depends(require_admin)):
    """Restore a full migration package: database, encryption key and uploads."""
    import sqlite3, zipfile
    raw = await file.read()
    try:
        zf = zipfile.ZipFile(io.BytesIO(raw))
    except zipfile.BadZipFile:
        raise HTTPException(status_code=400, detail="无效的迁移包：不是有效的 zip 文件")
    tmp_dir = os.path.join(BACKUP_DIR, f".import_{uuid.uuid4().hex}")
    os.makedirs(tmp_dir, exist_ok=True)
    try:
        names = set(zf.namelist())
        if "manifest.json" not in names:
            raise HTTPException(status_code=400, detail="无效的迁移包：缺少 manifest.json")
        try:
            manifest = json.loads(zf.read("manifest.json").decode("utf-8"))
        except Exception:
            raise HTTPException(status_code=400, detail="无效的迁移包：manifest.json 无法解析")
        if not isinstance(manifest, dict) or manifest.get("type") != MIGRATION_FORMAT:
            raise HTTPException(status_code=400, detail="无效的迁移包：格式不匹配，请使用本程序「下载迁移包」导出")
        if "device_manager.db" not in names or "secret.key" not in names:
            raise HTTPException(status_code=400, detail="无效的迁移包：缺少数据库或 secret.key")
        db_bytes = zf.read("device_manager.db")
        if not _is_sqlite_file(db_bytes):
            raise HTTPException(status_code=400, detail="无效的迁移包：数据库文件损坏")
        key_text = zf.read("secret.key").decode("utf-8", errors="ignore").strip()
        if not key_text:
            raise HTTPException(status_code=400, detail="无效的迁移包：secret.key 为空")
        tmp_db = os.path.join(tmp_dir, "device_manager.db")
        with open(tmp_db, "wb") as f:
            f.write(db_bytes)
        try:
            chk = sqlite3.connect(f"file:{tmp_db}?mode=ro", uri=True)
            try:
                ok = chk.execute("PRAGMA quick_check").fetchone()[0]
                has_users = chk.execute(
                    "SELECT name FROM sqlite_master WHERE type='table' AND name='users'").fetchone() is not None
            finally:
                chk.close()
        except sqlite3.DatabaseError:
            ok, has_users = "", False
        if ok != "ok" or not has_users:
            raise HTTPException(status_code=400, detail="无效的迁移包：数据库校验失败")
        perform_backup()  # safety backup of the current machine first
        _restore_database_from(tmp_db)
        # Replace the encryption key so the old machine's device passwords can be decrypted.
        key_path = os.path.join(BASE_DIR, "secret.key")
        with open(key_path, "w", encoding="utf-8") as f:
            f.write(key_text + "\n")
        try:
            os.chmod(key_path, 0o600)
        except OSError:
            pass
        # Replace attachments with those from the package.
        if os.path.isdir(UPLOAD_DIR):
            shutil.rmtree(UPLOAD_DIR)
        os.makedirs(UPLOAD_DIR, exist_ok=True)
        prefix = "uploads/"
        for info in zf.infolist():
            if info.is_dir() or not info.filename.startswith(prefix):
                continue
            rel = info.filename[len(prefix):].replace("\\", "/")
            dest = os.path.normpath(os.path.join(UPLOAD_DIR, rel))
            if not dest.startswith(os.path.normpath(UPLOAD_DIR) + os.sep):
                continue  # zip-slip protection
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with zf.open(info) as src_f, open(dest, "wb") as out_f:
                shutil.copyfileobj(src_f, out_f)
        Base.metadata.create_all(bind=engine)
    finally:
        zf.close()
        shutil.rmtree(tmp_dir, ignore_errors=True)
    message = "迁移包已导入，请重启服务以生效（登录密码、设备密码均使用原机器的）"
    if os.environ.get("DM_SECRET_KEY", "").strip():
        message += "。注意：当前机器设置了 DM_SECRET_KEY 环境变量，它会优先于迁移包内的 secret.key，请移除该变量后再重启"
    return {"ok": True, "message": message}


@app.post("/api/backups/{filename}/restore")
def restore_backup(filename: str, db: Session = Depends(get_db), _: User = Depends(require_admin)):
    filename = os.path.basename(filename)
    bp = os.path.join(BACKUP_DIR, filename)
    if not filename.endswith(".db") or not os.path.exists(bp):
        raise HTTPException(status_code=404, detail="备份不存在")
    perform_backup()
    _restore_database_from(bp)
    Base.metadata.create_all(bind=engine)
    # Restore uploads from matching backup
    ts = filename.replace("backup_", "").replace(".db", "")
    _restore_uploads_from_backup(ts)
    return {"ok": True}


# ---- Online Upgrade (v2.0) ----
def _read_version_json(path: str) -> dict:
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def _upgrade_staged_info() -> Optional[dict]:
    """Return info about the staged (uploaded but not applied) upgrade package."""
    if os.path.exists(UPGRADE_NEW_EXE) and os.path.exists(UPGRADE_VERSION_FILE):
        info = _read_version_json(UPGRADE_VERSION_FILE)
        return {
            "version": str(info.get("version", "")),
            "changelog": str(info.get("changelog", "")),
            "size_bytes": os.path.getsize(UPGRADE_NEW_EXE),
            "uploaded_at": datetime.fromtimestamp(
                os.path.getmtime(UPGRADE_NEW_EXE)).strftime("%Y-%m-%d %H:%M:%S"),
        }
    return None


@app.get("/api/upgrade/info")
def upgrade_info(_: User = Depends(require_admin)):
    return {
        "current_version": APP_VERSION,
        "frozen": bool(getattr(sys, "frozen", False)),
        "base_dir": BASE_DIR,
        "applying": os.path.exists(UPGRADE_APPLYING_FLAG),
        "staged": _upgrade_staged_info(),
    }


@app.post("/api/upgrade/upload")
async def upload_upgrade(file: UploadFile = File(...), db: Session = Depends(get_db),
                         admin_user: User = Depends(require_admin)):
    """上传升级包（zip：包含 DeviceManager.exe + version.json）"""
    contents = await file.read()
    if len(contents) > MAX_UPGRADE_SIZE:
        raise HTTPException(status_code=400, detail="升级包超过 300MB")
    try:
        import zipfile
        zf = zipfile.ZipFile(io.BytesIO(contents))
        names = set(zf.namelist())
        if "DeviceManager.exe" not in names:
            raise HTTPException(status_code=400, detail="升级包中缺少 DeviceManager.exe")
        if "version.json" not in names:
            raise HTTPException(status_code=400, detail="升级包中缺少 version.json")
        ver = json.loads(zf.read("version.json").decode("utf-8"))
        if not str(ver.get("version", "")).strip():
            raise HTTPException(status_code=400, detail="version.json 中 version 不能为空")
        # 校验新程序文件是有效的 PE 可执行文件（MZ 头）
        exe_bytes = zf.read("DeviceManager.exe")
        if len(exe_bytes) < 2 or exe_bytes[:2] != b"MZ":
            raise HTTPException(status_code=400, detail="DeviceManager.exe 不是有效的可执行文件")
        os.makedirs(UPGRADE_DIR, exist_ok=True)
        with open(UPGRADE_NEW_EXE, "wb") as f:
            f.write(exe_bytes)
        with open(UPGRADE_VERSION_FILE, "w", encoding="utf-8") as f:
            json.dump({"version": str(ver.get("version")), "changelog": str(ver.get("changelog", ""))},
                      f, ensure_ascii=False, indent=2)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"无效的升级包: {str(e)}")
    write_audit(db, admin_user.id, "upgrade", "system",
                detail=f"上传升级包 v{ver.get('version', '')}")
    return {"ok": True, "version": str(ver.get("version", "")),
            "changelog": str(ver.get("changelog", ""))}


@app.post("/api/upgrade/apply")
def apply_upgrade(db: Session = Depends(get_db), admin_user: User = Depends(require_admin)):
    """应用升级：自动备份数据 → 替换程序文件 → 自动重启（保留数据库与附件）"""
    if not getattr(sys, "frozen", False):
        raise HTTPException(status_code=400,
                            detail="当前为开发模式，在线升级仅支持打包后的 DeviceManager.exe 运行环境")
    if os.path.exists(UPGRADE_APPLYING_FLAG):
        raise HTTPException(status_code=400, detail="升级正在进行中，请稍候")
    if not os.path.exists(UPGRADE_NEW_EXE):
        raise HTTPException(status_code=400, detail="请先上传升级包")
    # 1. 升级前自动备份当前数据（数据库 + 附件）
    perform_backup()
    # 2. 生成升级脚本：等待响应返回 → 结束当前进程 → 替换 exe → 重启
    #    使用 PowerShell：按 exe 路径精确结束进程（PyInstaller 有 bootloader+python
    #    两个同名进程，且不能误杀其它实例），Start-Process 可靠重启。
    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
    old_exe = os.path.join(BASE_DIR, f"DeviceManager_old_{ts}.exe")
    target_exe = os.path.join(BASE_DIR, "DeviceManager.exe")
    ps1_path = os.path.join(BASE_DIR, "upgrade_apply.ps1")
    port = os.environ.get("DM_PORT", "8000")
    ps1_content = f"""$ErrorActionPreference = 'SilentlyContinue'
Start-Sleep -Seconds 5
# 只结束从当前 exe 路径启动的进程（含 bootloader 与 python 子进程），不影响其它实例
Get-Process -Name DeviceManager -ErrorAction SilentlyContinue | Where-Object {{ $_.Path -eq '{target_exe}' }} | Stop-Process -Force
Start-Sleep -Seconds 2
if (Test-Path '{target_exe}') {{ Move-Item -Force '{target_exe}' '{old_exe}' }}
Move-Item -Force '{UPGRADE_NEW_EXE}' '{target_exe}'
$env:DM_PORT = '{port}'
Start-Process -FilePath '{target_exe}' -WorkingDirectory '{BASE_DIR}' -WindowStyle Hidden
Start-Sleep -Seconds 2
Remove-Item -Force '{UPGRADE_VERSION_FILE}' -ErrorAction SilentlyContinue
Remove-Item -Force '{UPGRADE_APPLYING_FLAG}' -ErrorAction SilentlyContinue
Remove-Item -Force '{ps1_path}' -ErrorAction SilentlyContinue
"""
    try:
        with open(ps1_path, "w", encoding="utf-8") as f:
            f.write(ps1_content)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"无法写入升级脚本: {str(e)}")
    # 3. 标记升级中
    try:
        with open(UPGRADE_APPLYING_FLAG, "w") as f:
            f.write(ts)
    except Exception:
        pass
    write_audit(db, admin_user.id, "upgrade", "system",
                detail=f"应用升级 v{_read_version_json(UPGRADE_VERSION_FILE).get('version', '')}，服务将自动重启")
    # 4. 分离启动升级脚本（不阻塞响应）。
    #    注意：不能加 DETACHED_PROCESS，实测该 flag 下 powershell 无法执行；
    #    CREATE_NO_WINDOW 足够隐藏窗口，父进程退出后脚本仍会继续运行。
    try:
        subprocess.Popen(
            ["powershell", "-NoProfile", "-WindowStyle", "Hidden",
             "-ExecutionPolicy", "Bypass", "-File", ps1_path],
            cwd=BASE_DIR,
            creationflags=subprocess.CREATE_NO_WINDOW,
            close_fds=True,
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"无法启动升级脚本: {str(e)}")
    return {"ok": True, "message": "升级已开始，服务将自动重启，请稍后刷新页面"}


@app.post("/api/upgrade/cancel")
def cancel_upgrade(db: Session = Depends(get_db), admin_user: User = Depends(require_admin)):
    """取消已上传但未应用的升级包"""
    for p in (UPGRADE_NEW_EXE, UPGRADE_VERSION_FILE):
        try:
            if os.path.exists(p):
                os.remove(p)
        except Exception:
            pass
    write_audit(db, admin_user.id, "upgrade", "system", detail="取消待应用的升级包")
    return {"ok": True}


# ---- Dashboard ----
@app.get("/api/dashboard")
def get_dashboard(db: Session = Depends(get_db), current_user: User = Depends(get_current_user)):
    vis = _visible_devices_query(db, current_user).subquery()
    visible_ids = db.query(vis.c.id)
    dc = db.query(func.count(vis.c.id)).scalar() or 0
    ac = db.query(func.count(DeviceAccount.id)).filter(DeviceAccount.device_id.in_(visible_ids)).scalar() or 0
    uc = db.query(func.count(User.id)).scalar() or 0
    network_count = db.query(func.count(Device.id)).filter(
        Device.id.in_(visible_ids), Device.is_network_involved == True
    ).scalar() or 0
    today = beijing_now().replace(hour=0, minute=0, second=0, microsecond=0)
    tl = db.query(func.count(AuditLog.id)).filter(AuditLog.created_at >= today).scalar() or 0
    ts = {}
    for t, c in db.query(Device.device_type, func.count(Device.id)).filter(Device.id.in_(visible_ids)).group_by(Device.device_type).all():
        ts[str(t)] = c
    # Last 7 days activity, oldest first (for the dashboard sparkline).
    week_start = today - timedelta(days=6)
    buckets = {(week_start + timedelta(days=i)).date(): 0 for i in range(7)}
    for (created_at,) in db.query(AuditLog.created_at).filter(AuditLog.created_at >= week_start).all():
        if created_at and created_at.date() in buckets:
            buckets[created_at.date()] += 1
    weekly_logs = [buckets[(week_start + timedelta(days=i)).date()] for i in range(7)]
    # Recent activity (audit details are admin-only)
    recent_logs = []
    if current_user.role == "admin":
        recent = db.query(AuditLog).order_by(AuditLog.created_at.desc()).limit(8).all()
        recent_logs = [{
            "id": l.id, "username": l.user.username if l.user else "",
            "action": l.action, "target_type": l.target_type,
            "detail": l.detail, "created_at": l.created_at.isoformat() if l.created_at else "",
        } for l in recent]
    # 弱密码账户统计（对可见设备账户解密后评分）
    weak_count = 0
    acct_rows = db.query(DeviceAccount.password_encrypted).filter(
        DeviceAccount.device_id.in_(visible_ids)
    ).all()
    for (enc,) in acct_rows:
        try:
            if check_password_strength(decrypt_password(enc)).level == "weak":
                weak_count += 1
        except Exception:
            continue
    return {"device_count": dc, "account_count": ac, "user_count": uc,
            "network_device_count": network_count,
            "today_logs": tl, "type_stats": ts, "recent_logs": recent_logs,
            "weekly_logs": weekly_logs, "weak_password_count": weak_count}


@app.get("/api/security/weak-passwords")
def list_weak_passwords(limit: int = Query(50, ge=1, le=200),
                        db: Session = Depends(get_db),
                        current_user: User = Depends(require_secret_access)):
    """List weak accounts for roles allowed to handle secrets (no plaintext returned)."""
    vis = _visible_devices_query(db, current_user).subquery()
    rows = (
        db.query(DeviceAccount, Device)
        .join(Device, Device.id == DeviceAccount.device_id)
        .filter(Device.id.in_(db.query(vis.c.id)))
        .all()
    )
    items = []
    for account, device in rows:
        try:
            strength = check_password_strength(decrypt_password(account.password_encrypted))
        except Exception:
            continue
        if strength.level != "weak":
            continue
        items.append({
            "device_id": device.id,
            "device_name": device.name,
            "account_id": account.id,
            "account_name": account.username,
            "score": strength.score,
            "level": strength.level,
            "feedback": strength.feedback,
            "updated_at": account.updated_at.isoformat() if account.updated_at else "",
        })
    items.sort(key=lambda item: (item["score"], item["updated_at"]))
    return {"total": len(items), "items": items[:limit]}


# ---- Static files ----

@app.get("/{full_path:path}")
async def serve_frontend(full_path: str):
    fp = os.path.join(FRONTEND_DIR, full_path if full_path else "index.html")
    if os.path.isfile(fp): return FileResponse(fp)
    ip = os.path.join(FRONTEND_DIR, "index.html")
    if os.path.isfile(ip): return FileResponse(ip)
    return {"message": "前端未构建"}


def _announce_lan_endpoint(urls, fingerprint, dialog):
    """把局域网访问地址与证书指纹写给运维（控制台日志 + 首次生成时弹一次）。"""
    lines = ["局域网 / 手机访问地址：", *urls, ""]
    if fingerprint:
        lines += ["证书指纹（SHA-256）：", fingerprint, ""]
    lines += ["桌面端请继续用 http://127.0.0.1:%s （无需证书）。" % os.environ.get("DM_PORT", "8000"),
              "手机端首次连接会提示证书不受信任，核对指纹后确认即可。"]
    message = "\n".join(lines)
    try:
        print(f"[DeviceManager] {message}", flush=True)
    except Exception:
        pass
    if dialog and getattr(sys, "frozen", False) and os.name == "nt":
        def _show():
            try:
                import ctypes
                ctypes.windll.user32.MessageBoxW(None, message, "设备管理器 - 局域网访问", 0x40)
            except Exception:
                pass
        threading.Thread(target=_show, daemon=True).start()


if __name__ == "__main__":
    import uvicorn

    http_port = int(os.environ.get("DM_PORT", "8000"))
    # 默认与 HTTP 同端口：同一端口上回环走 HTTP、局域网地址走 HTTPS，互不干扰
    https_port = int(os.environ.get("DM_TLS_PORT", str(http_port)))
    cert_file = os.environ.get("DM_TLS_CERT_FILE", "")
    key_file = os.environ.get("DM_TLS_KEY_FILE", "")
    if bool(cert_file) != bool(key_file):
        raise RuntimeError("DM_TLS_CERT_FILE 和 DM_TLS_KEY_FILE 必须同时配置")

    fingerprint = ""
    generated = False
    if not cert_file:
        # 没配证书就用自签名证书顶上：局域网依然加密，但不给运维加手工签发门槛
        try:
            cert_file, key_file, generated = tls_bootstrap.ensure_certificate(BASE_DIR)
        except Exception as exc:
            cert_file = key_file = ""
            print(f"[DeviceManager] 自签名证书生成失败，本次仅提供本机访问：{exc}", flush=True)

    if cert_file and https_port > 0:
        try:
            fingerprint = tls_bootstrap.fingerprint_of(cert_file)
        except Exception:
            fingerprint = ""
        lan_urls = [f"https://{ip}:{https_port}" for ip in tls_bootstrap.local_ipv4_addresses()]
        _announce_lan_endpoint(lan_urls, fingerprint, dialog=generated)
        # 局域网 HTTPS 监听（具体 IP 的绑定优先于 0.0.0.0，所以回环仍是明文 HTTP）
        threading.Thread(
            target=uvicorn.run,
            kwargs=dict(app=app, host=os.environ.get("DM_BIND_HOST", "0.0.0.0"),
                        port=https_port, ssl_certfile=cert_file, ssl_keyfile=key_file),
            daemon=True, name="lan-https",
        ).start()

    # 桌面端固定回环明文：浏览器不弹证书警告，启动脚本打开的地址保持不变
    uvicorn.run(app, host="127.0.0.1", port=http_port)
