"""Regression coverage for upgrade failures that must not strand an installation."""
import io
import json
import zipfile

import pytest

import updater


def build_zip(exe=b"MZtest", **extra):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w") as archive:
        archive.writestr("DeviceManager.exe", exe)
        meta = {"version": "261218", **extra}
        archive.writestr("version.json", json.dumps(meta).encode("utf-8-sig"))
    return stream


def test_hash_bom_and_integrity(tmp_path):
    svc = updater.Upgrade(tmp_path)
    meta = updater.stage(build_zip(), svc.exe, svc.manifest)
    assert meta["sha256"] == updater.digest(svc.exe)
    assert updater.read_json(svc.manifest)["version"] == "261218"
    with pytest.raises(ValueError, match="PE"):
        updater.verify(svc.exe, meta["sha256"])
    svc.exe.write_bytes(b"changed")
    with pytest.raises(ValueError, match="已变化"):
        updater.verify(svc.exe, meta["sha256"])


def test_invalid_upload_preserves_staged(tmp_path):
    svc = updater.Upgrade(tmp_path)
    svc.exe.write_bytes(b"original")
    with pytest.raises(ValueError, match="SHA-256"):
        updater.stage(build_zip(sha256="oops"), svc.exe, svc.manifest)
    assert svc.exe.read_bytes() == b"original"
    assert not list(svc.folder.glob("*.part"))


def test_oversize_uncompressed_rejected(tmp_path, monkeypatch):
    svc = updater.Upgrade(tmp_path)
    monkeypatch.setattr(updater, "MAX_SIZE", 1024)
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("DeviceManager.exe", b"MZ" + bytes(8192))
        z.writestr("version.json", '{"version":"261218"}')
    with pytest.raises(ValueError, match="解压"):
        updater.stage(stream, svc.exe, svc.manifest)
    assert not svc.exe.exists()


def test_backup_or_worker_failure_keeps_service(tmp_path, monkeypatch):
    svc = updater.Upgrade(tmp_path)

    def fail(*args):
        raise OSError("disk full")

    monkeypatch.setattr(updater.shutil, "copy2", fail)
    for backup in (fail, lambda: None):
        job = svc.begin("1", {"version": "2", "sha256": "test"})
        svc.prepare(job, backup, lambda _: pytest.fail("must not shut down"))
        assert not svc.flag.exists()
        assert updater.read_json(svc.status)["phase"] == "failed"
        assert "disk full" in updater.read_json(svc.status)["message"]


def test_startup_does_not_claim_success(tmp_path, monkeypatch):
    svc = updater.Upgrade(tmp_path)
    job = svc.begin("1", {"version": "2", "sha256": "test"})
    monkeypatch.setenv("DM_UPDATE_INSTANCE", job["id"])
    svc.recover_interrupted()
    assert svc.flag.exists()
    monkeypatch.delenv("DM_UPDATE_INSTANCE")
    svc.recover_interrupted()
    assert not svc.flag.exists()
    assert updater.read_json(svc.status)["phase"] == "failed"


def test_only_one_job_and_no_mutation_in_flight(client, admin_token, tmp_path, monkeypatch):
    flag = tmp_path / "upgrade_applying.flag"
    flag.touch()
    monkeypatch.setattr("main.UPGRADE_APPLYING_FLAG", str(flag))
    monkeypatch.setattr("main.sys", type("S", (), {"frozen": True})())
    assert client.post("/api/upgrade/cancel", headers=admin_token).status_code == 409
    assert client.post("/api/upgrade/apply", headers=admin_token).status_code == 409
    response = client.post("/api/upgrade/upload", headers=admin_token,
                           files={"file": ("test.zip", build_zip().getvalue())})
    assert response.status_code == 409
    assert client.post("/api/backups", headers=admin_token).status_code == 503
    assert client.get("/api/upgrade/info", headers=admin_token).json()["applying"]


def test_probe_not_public(client):
    assert client.get("/api/upgrade/health").status_code == 404


def test_replace_retries_permission_error(tmp_path, monkeypatch):
    original = updater.os.replace
    attempts = []

    def sometimes_locked(src, dest):
        attempts.append(1)
        if len(attempts) < 3:
            raise PermissionError()
        original(src, dest)

    monkeypatch.setattr(updater.os, "replace", sometimes_locked)
    source = tmp_path / "candidate.exe"
    source.write_bytes(b"test")
    updater.replace(source, tmp_path / "current.exe")
    assert len(attempts) == 3
