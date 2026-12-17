"""Manual integration test: python backend/tests/smoke_windows.py [starting.exe] [upgrade.zip]."""
import io
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
import zipfile

import httpx

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
import tls_bootstrap
from updater import digest, read_json


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def exercise(home, start, package):
    exe = home / "DeviceManager.exe"
    shutil.copyfile(start, exe)
    key = secrets.token_hex(32)
    (home / "secret.key").write_text(key)
    tls_bootstrap.ensure_certificate(str(home))
    port, tls_port = free_port(), free_port()
    env = dict(os.environ, DM_PORT=str(port), DM_TLS_PORT=str(tls_port), DM_BIND_HOST="127.0.0.1")
    for name in ("DM_SECRET_KEY", "DM_TLS_CERT_FILE", "DM_TLS_KEY_FILE", "DM_UPDATE_INSTANCE"):
        env.pop(name, None)
    subprocess.Popen([str(exe)], cwd=home.parent, env=env, creationflags=subprocess.CREATE_NO_WINDOW)
    with httpx.Client(base_url=f"http://127.0.0.1:{port}/api/", trust_env=False, timeout=20) as api:
        for _ in range(90):
            try:
                token = api.post("auth/login", json={"username": "admin", "password": "admin123"})
                break
            except httpx.TransportError:
                time.sleep(0.5)
        else:
            raise RuntimeError("Server failed to start")
        api.headers["Authorization"] = "Bearer " + token.raise_for_status().json()["access_token"]
        version = api.get("upgrade/info").raise_for_status().json()["current_version"]
        device = api.post("devices", json={
            "name": "Switch-001", "device_type": "交换机", "ips": [], "macs": [],
            "accounts": [{"username": "test", "password": "Local-test-1234", "notes": ""}]
        }).raise_for_status().json()
        api.post(f"devices/{device['id']}/files", files={"files": ("notes.txt", b"sample")}).raise_for_status()
        with zipfile.ZipFile(package) as z:
            manifest = json.loads(z.read("version.json"))
        for mismatch in (True, False):
            if mismatch:
                data = io.BytesIO()
                with zipfile.ZipFile(data, "w") as z:
                    z.write(start, "DeviceManager.exe")
                    z.writestr("version.json", json.dumps({"version": "0.0.0-test"}))
                content = data.getvalue()
            else:
                content = package.read_bytes()
            stage = api.post("upgrade/upload", files={"file": ("release.zip", content)})
            stage.raise_for_status()
            job = api.post("upgrade/apply", params={"sha256": stage.json()["sha256"]}).raise_for_status().json()["job"]
            end = time.monotonic() + 250
            while time.monotonic() < end:
                status = read_json(home / "upgrade" / "status.json")
                assert status["id"] == job["id"]
                if status["phase"] in ("success", "failed", "rolled_back"):
                    break
                time.sleep(0.5)
            print(version, "->", status["target"], status["phase"], status["message"], flush=True)
            assert status["phase"] == ("rolled_back" if mismatch else "success")
            info = api.get("upgrade/info").raise_for_status().json()
            assert not info["applying"] and info["staged"] is None
            assert info["current_version"] == (version if mismatch else manifest["version"])
            assert api.get("dashboard").json()["device_count"] == 1
            assert (home / "secret.key").read_text() == key
            account = api.get(f"devices/{device['id']}").json()["accounts"][0]
            assert api.get(f"accounts/{account['id']}/password").json()["password"] == "Local-test-1234"
            assert any(p.read_bytes() == b"sample" for p in (home / "uploads").rglob("*.txt"))
            snapshot = max((home / "backups").glob("backup_*.db"))
            with sqlite3.connect(snapshot) as db:
                assert db.execute("select count(*) from devices").fetchone() == (1,)
            db.close()
            with zipfile.ZipFile(max((home / "backups").glob("uploads_*.zip"))) as z:
                assert any(z.read(name) == b"sample" for name in z.namelist())
        assert digest(exe) == manifest["sha256"]
        assert any(home.glob("DeviceManager_old_*.exe"))
        print("Verified EXE, database, encrypted account, key, file, snapshots and original token.")


if __name__ == "__main__":
    deploy = BACKEND.parent / "deploy"
    start = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else deploy / "DeviceManager.exe"
    package = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else deploy / (
        "DeviceManager-upgrade-v" + read_json(deploy / "version.json")["version"] + ".zip")
    with tempfile.TemporaryDirectory(prefix="DM 测试 ' ") as tmp:
        home = Path(tmp) / "app"
        home.mkdir()
        try:
            exercise(home, start, package)
        except Exception:
            for log in [home / "server.log", home / "upgrade" / "upgrade.log"]:
                if log.exists():
                    print(log.read_text(encoding="utf-8", errors="replace")[-1500:])
            raise
        finally:
            # Only clean up the two binaries launched inside this unique temporary directory.
            subprocess.run(["powershell.exe", "-NoProfile", "-Command",
                            "Get-Process -Name DeviceManager,DeviceManager_update -ErrorAction SilentlyContinue | "
                            "Where-Object { $_.Path -in @($env:DM_TEST_APP,$env:DM_TEST_WORKER) } | "
                            "Stop-Process -Force"], creationflags=subprocess.CREATE_NO_WINDOW,
                           env=dict(os.environ, DM_TEST_APP=str(home / "DeviceManager.exe"),
                                    DM_TEST_WORKER=str(home / "upgrade" / "DeviceManager_update.exe")))
            time.sleep(1)
