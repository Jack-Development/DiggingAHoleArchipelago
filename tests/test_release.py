import zipfile

import build


def test_versions_agree():
    assert len(set(build.versions().values())) == 1, build.versions()


def test_release_files(tmp_path, monkeypatch):
    monkeypatch.setattr(build, "DIST", tmp_path)
    apworld, mod, tracker = build.build("0.0.0")
    names = {path: zipfile.ZipFile(path).namelist() for path in (apworld, mod, tracker)}
    assert all(name.startswith("agadah/") for name in names[apworld])
    assert {"agadah/__init__.py", "agadah/client.py", "agadah/archipelago.json"} <= set(names[apworld])
    assert {"install.ps1", "AGADAHArchipelago/enabled.txt", "AGADAHArchipelago/lock.png",
            "AGADAHArchipelago/Scripts/main.lua"} <= set(names[mod])
    assert not any(name.lower().endswith(".dll") for name in names[mod])  # UE4SS is not redistributed
    assert {"manifest.json", "scripts/init.lua", "images/hole.png"} <= set(names[tracker])
