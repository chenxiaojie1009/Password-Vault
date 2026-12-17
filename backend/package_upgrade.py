"""Build the online update and a portable first-install kit for Windows."""
import json
from pathlib import Path
import zipfile

from updater import digest

HERE = Path(__file__).resolve().parent
DEPLOY = HERE.parent / "deploy"


def package(kind="upgrade"):
    release = json.loads((DEPLOY / "version.json").read_text(encoding="utf-8-sig"))
    exe = HERE / "dist" / "DeviceManager.exe"
    release["sha256"] = digest(exe)
    target = exe.with_name(f"DeviceManager-{kind}-v{release['version']}.zip")
    with zipfile.ZipFile(target, "w") as archive:
        archive.write(exe, exe.name)
        archive.writestr("version.json", json.dumps(release, ensure_ascii=False, indent=2))
        if kind == "Windows":
            # Never include local databases, secrets, logs or HA configuration.
            for name in ("启动.vbs", "开机自启.vbs", "watchdog.ps1"):
                archive.write(DEPLOY / name, name)
    print(target)
    print("DeviceManager.exe SHA-256", release["sha256"])


if __name__ == "__main__":
    package()
    package("Windows")
