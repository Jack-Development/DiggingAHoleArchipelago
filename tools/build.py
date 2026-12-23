"""Builds the release files into dist/: the apworld, the mod zip and the PopTracker pack.

python tools/build.py            build
python tools/build.py --check    only check that all version numbers agree
"""
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
SKIP = {"__pycache__", "test"}


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def versions() -> dict[str, str | None]:
    lua = re.search(r'^local VERSION = "(.+)"', read("mod/AGADAHArchipelago/Scripts/main.lua"), re.M)
    log = re.search(r"^## (\d+\.\d+\.\d+)", read("CHANGELOG.md"), re.M)
    return {
        "archipelago.json": json.loads(read("apworld/agadah/archipelago.json"))["world_version"],
        "main.lua": lua and lua[1],
        "PopTracker manifest": json.loads(read("poptracker/manifest.json"))["package_version"],
        "CHANGELOG.md": log and log[1],
    }


def add_folder(archive: zipfile.ZipFile, folder: Path, prefix: str) -> None:
    for file in sorted(folder.rglob("*")):
        inside = file.relative_to(folder)
        if file.is_file() and not SKIP & set(inside.parts):
            archive.write(file, f"{prefix}{inside.as_posix()}")


def build(version: str) -> list[Path]:
    DIST.mkdir(exist_ok=True)
    files = [DIST / "agadah.apworld", DIST / f"AGADAHArchipelago-{version}.zip",
             DIST / f"agadah-poptracker-{version}.zip"]
    with zipfile.ZipFile(files[0], "w", zipfile.ZIP_DEFLATED) as archive:
        # version and compatible_version describe the container format, see Archipelago's apworld specification
        manifest = json.loads(read("apworld/agadah/archipelago.json")) | {"version": 7, "compatible_version": 7}
        archive.writestr("agadah/archipelago.json", json.dumps(manifest))
        for file in sorted((ROOT / "apworld/agadah").rglob("*")):
            inside = file.relative_to(ROOT / "apworld")
            if file.is_file() and file.name != "archipelago.json" and not SKIP & set(inside.parts):
                archive.write(file, inside.as_posix())
    with zipfile.ZipFile(files[1], "w", zipfile.ZIP_DEFLATED) as archive:
        add_folder(archive, ROOT / "mod/AGADAHArchipelago", "AGADAHArchipelago/")
        for name in ("install.ps1", "install.bat"):
            archive.write(ROOT / "mod" / name, name)
        archive.write(ROOT / "LICENSE", "LICENSE")
    with zipfile.ZipFile(files[2], "w", zipfile.ZIP_DEFLATED) as archive:
        add_folder(archive, ROOT / "poptracker", "")
    return files


def main() -> None:
    found = versions()
    if len(set(found.values())) != 1 or None in found.values():
        sys.exit(f"Version numbers differ: {found}")
    version = found["archipelago.json"]
    print("version", version)
    if "--check" not in sys.argv:
        for file in build(version):
            print(f"{file.relative_to(ROOT)}  {file.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
