"""Windows one-file updater. The worker must run before importing the web app or DB."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from datetime import datetime
from contextlib import suppress
from uuid import uuid4
import zipfile

MAX_SIZE = 300 * 1024 * 1024
WORKER = "DeviceManager_update.exe"
ACTIVE = {"backup", "preparing", "restarting", "checking", "rollback"}


def read_json(path):
    try:
        value = json.loads(Path(path).read_text(encoding="utf-8-sig"))
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def write_json(path, data):
    path = Path(path)
    tmp = path.with_name(f".{path.name}.{uuid4().hex}.tmp")
    try:
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
        replace(tmp, path, timeout=2)
    finally:
        tmp.unlink(missing_ok=True)


def replace(src, dest, timeout=40):
    # The PyInstaller bootloader and antivirus may still have open handles.
    end = time.monotonic() + timeout
    while True:
        try:
            os.replace(src, dest)
            return
        except PermissionError:
            if time.monotonic() >= end:
                raise
            time.sleep(0.25)


def digest(path):
    with open(path, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def stage(stream, exe, manifest):
    """Only ever write fixed filenames. Validate the whole ZIP before publishing."""
    stream.seek(0, 2)
    if stream.tell() > MAX_SIZE:
        raise ValueError("升级包超过 300 MB")
    stream.seek(0)
    exe = Path(exe)
    exe.parent.mkdir(parents=True, exist_ok=True)
    tmp = exe.with_name(f".{uuid4().hex}.part")
    try:
        with zipfile.ZipFile(stream) as package:
            names = package.namelist()
            for name in ("DeviceManager.exe", "version.json"):
                if name not in names:
                    raise ValueError(f"升级包根目录缺少 {name}")
                if names.count(name) != 1:
                    raise ValueError(f"升级包中存在重复的 {name}")
            if package.getinfo("version.json").file_size > 65536:
                raise ValueError("版本信息超过 64 KB")
            info = json.loads(package.read("version.json").decode("utf-8-sig"))
            if not isinstance(info, dict) or not isinstance(info.get("version"), (str, int)):
                raise ValueError("version.json 缺少版本号")
            version = str(info["version"]).strip().removeprefix("v")
            if not re.fullmatch(r"[0-9][0-9A-Za-z.+_-]{0,63}", version):
                raise ValueError("版本号格式不正确")
            if package.getinfo("DeviceManager.exe").file_size > MAX_SIZE:
                raise ValueError("解压后的程序超过 300 MB")
            with package.open("DeviceManager.exe") as src, tmp.open("xb") as out:
                if src.read(2) != b"MZ":
                    raise ValueError("DeviceManager.exe 不是有效的可执行文件")
                out.write(b"MZ")
                shutil.copyfileobj(src, out, 1024 * 1024)
        checksum = digest(tmp)
        if "sha256" in info and str(info["sha256"]).lower() != checksum:
            raise ValueError("程序 SHA-256 与 version.json 不符，请重新获取升级包")
        metadata = {"version": version, "changelog": str(info.get("changelog", "")),
                    "sha256": checksum}
        replace(tmp, exe, timeout=2)
        try:
            write_json(manifest, metadata)
        except Exception:
            exe.unlink(missing_ok=True)
            raise
        return metadata
    finally:
        tmp.unlink(missing_ok=True)


def verify(exe, checksum):
    if digest(exe) != checksum:
        raise ValueError("升级文件已变化，请取消并重新上传")
    with open(exe, "rb") as f:
        f.seek(60)
        offset = int.from_bytes(f.read(4), "little")
        if offset < 64 or offset > MAX_SIZE or f.seek(offset) != offset or f.read(4) != b"PE\0\0":
            raise ValueError("程序缺少 Windows PE 文件头，请重新打包")


def launch(path, *args, instance=""):
    return subprocess.Popen(
        [str(path), *args], cwd=path.parent, close_fds=True,
        env={**os.environ, "PYINSTALLER_RESET_ENVIRONMENT": "1", "DM_UPDATE_INSTANCE": instance},
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )


def wait_for_service(process, instance, expected, timeout=90):
    port = int(os.environ.get("DM_PORT", "8000"))
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if process.poll() is not None:
            raise RuntimeError(f"程序提前退出，退出码 {process.returncode}")
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
        try:
            conn.request("GET", "/api/upgrade/health", headers={"X-Update-Instance": instance})
            response = conn.getresponse()
            if response.status == 200:
                version = json.loads(response.read(2048)).get("version")
                if version != expected:
                    raise RuntimeError(f"实际版本 {version} 与预期版本 {expected} 不符")
                return
        except (OSError, http.client.HTTPException, ValueError, AttributeError):
            pass
        finally:
            conn.close()
        time.sleep(0.5)
    raise TimeoutError("服务启动检查超时")


def stop_candidate(process):
    # Only the process tree explicitly started by this worker, never by name.
    if process.poll() is None:
        tool = Path(os.environ["SystemRoot"]) / "System32" / "taskkill.exe"
        subprocess.run([str(tool), "/PID", str(process.pid), "/T", "/F"],
                       creationflags=subprocess.CREATE_NO_WINDOW, timeout=15, check=False)
        process.wait(timeout=15)


class Upgrade:
    def __init__(self, home):
        self.home = Path(home)
        self.folder = self.home / "upgrade"
        self.folder.mkdir(exist_ok=True)
        self.exe = self.folder / "DeviceManager_new.exe"
        self.manifest = self.folder / "version.json"
        self.flag = self.home / "upgrade_applying.flag"
        self.status = self.folder / "status.json"
        self.ready = self.folder / "ready.json"
        self.stopped = self.folder / "stopped.json"

    def update(self, job, phase, message):
        job.update(phase=phase, message=message, updated_at=datetime.now().isoformat(timespec="seconds"))
        write_json(self.status, job)
        if phase not in ACTIVE:
            self.flag.unlink(missing_ok=True)
        else:
            self.flag.touch()
        try:
            with (self.folder / "upgrade.log").open("a", encoding="utf-8") as log:
                log.write(f"{job['updated_at']} {job['id']} {phase} {message}\n")
        except OSError:
            pass

    def recover_interrupted(self):
        # A regular start has no worker. A worker-launched EXE must not clear
        # the flag before the independent health check completes.
        if not self.flag.exists() or os.environ.get("DM_UPDATE_INSTANCE"):
            return
        job = read_json(self.status)
        if job.get("phase") in ACTIVE:
            self.update(job, "failed", "上次升级中断，请核对当前版本和升级日志")
        else:
            self.flag.unlink(missing_ok=True)

    def begin(self, current, staged):
        job = {"id": uuid4().hex, "previous": current, "target": staged["version"],
               "sha256": staged["sha256"]}
        self.flag.touch(exist_ok=False)
        try:
            self.update(job, "backup", "正在备份数据库和附件")
        except Exception:
            self.flag.unlink(missing_ok=True)
            raise
        return job

    def prepare(self, job, backup, shutdown):
        try:
            backup()
            self.update(job, "preparing", "备份完成，正在启动更新程序")
            worker = self.folder / WORKER
            shutil.copy2(sys.executable, worker)
            proc = launch(worker, "--apply-update", job["id"], Path(sys.executable).name)
            deadline = time.monotonic() + 60
            while time.monotonic() < deadline:
                reply = read_json(self.ready)
                if reply.get("id") == job["id"]:
                    if reply.get("error"):
                        raise RuntimeError(reply["error"])
                    if proc.poll() is None:
                        self.update(job, "restarting", "正在重启服务")
                        shutdown(job["id"])
                        return
                if proc.poll() is not None:
                    raise RuntimeError("更新程序提前退出")
                time.sleep(0.2)
            raise TimeoutError("更新程序未就绪")
        except Exception as exc:
            self.update(job, "failed", f"升级准备失败，原程序仍在运行。{exc}")

    def run_worker(self, job_id, filename):
        job = read_json(self.status)
        if (job.get("id") != job_id or job.get("phase") != "preparing"
                or not self.flag.exists() or Path(filename).name != filename
                or not filename.lower().endswith(".exe")):
            return
        target = self.home / filename
        stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        old = self.home / f"DeviceManager_old_{stamp}_{job_id[:6]}.exe"
        try:
            verify(self.exe, job["sha256"])
            shutil.copy2(target, old)
            if digest(old) != digest(target):
                raise RuntimeError("原程序副本校验失败")
        except Exception as exc:
            write_json(self.ready, {"id": job_id, "error": str(exc)})
            return
        write_json(self.ready, {"id": job_id})
        deadline = time.monotonic() + 90
        while read_json(self.stopped).get("id") != job_id:
            if not self.flag.exists() or read_json(self.status).get("id") != job_id:
                return
            if time.monotonic() >= deadline:
                self.update(job, "failed", "等待原服务退出超时，未替换程序")
                return
            time.sleep(0.2)
        self.install(job, target, old)

    def install(self, job, target, old):
        proc = None
        replaced = False
        try:
            verify(self.exe, job["sha256"])
            replace(self.exe, target)
            replaced = True
            self.update(job, "checking", "正在检查新服务和版本号")
            proc = launch(target, instance=job["id"])
            wait_for_service(proc, job["id"], job["target"])
        except Exception as exc:
            try:
                # A full disk or locked status file should not prevent recovery.
                with suppress(OSError):
                    self.update(job, "rollback", f"正在恢复原程序。{exc}")
                if proc is not None:
                    stop_candidate(proc)
                if replaced:
                    replace(old, target)
                restored = launch(target, instance=job["id"])
                wait_for_service(restored, job["id"], job["previous"])
            except Exception as failure:
                self.update(job, "failed", f"升级失败。{exc}。自动恢复失败，请检查程序目录。{failure}")
            else:
                self.update(job, "rolled_back", f"已恢复原版本。{exc}")
            return
        # Release the lock only after finishing all work on the staged package.
        with suppress(OSError):
            self.manifest.unlink(missing_ok=True)
        self.update(job, "success", f"已启动并验证 v{job['target']}")
