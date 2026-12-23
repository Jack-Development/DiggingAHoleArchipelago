# Contributing

## Layout

| Folder | |
| --- | --- |
| `apworld/agadah` | The Archipelago world and the client. `data.py` holds every name and id |
| `mod/AGADAHArchipelago` | The in-game mod (UE4SS Lua) |
| `poptracker` | The PopTracker pack. Items, locations and ids are written by `tools/make_tracker.py` |
| `tests` | Tests of the mod, the pack and the release files |
| `tools` | Build scripts |

The mod and the client exchange two small text files in `%LOCALAPPDATA%\AGADAH_Archipelago`. The format is described
at the top of `client.py`.

## Running the tests

Clone Archipelago next to this repository, copy the world into it and install what it needs:

```
git clone --depth 1 --branch 0.6.8 https://github.com/ArchipelagoMW/Archipelago ../Archipelago
cp -r apworld/agadah ../Archipelago/worlds/
pip install -r ../Archipelago/requirements.txt pytest pytest-subtests lupa
export SKIP_REQUIREMENTS_UPDATE=1 ARCHIPELAGO_PATH=$PWD/../Archipelago
pytest tests
cd ../Archipelago && pytest worlds/agadah
```

`tests/game_stub.lua` stands in for the game, so the mod can be tested without it. Try changes in the real game as well.

## Changing things

- Ids in `data.py` must not change between releases. The mod has its own copy of them in `main.lua`.
- After changing `data.py`, run `python tools/make_tracker.py`.
- After changing the logic in `__init__.py`, change `poptracker/scripts/logic.lua` too. A test compares them.
- Raise `VERSION` in `data.py` only when older multiworlds stop working.

## Releasing

1. Set the new version in `archipelago.json`, `main.lua`, the PopTracker `manifest.json` and `CHANGELOG.md`.
   `python tools/build.py --check` tells you if one is missing.
2. Push a tag such as `v0.3.0`. GitHub runs the tests, builds the files and publishes the release.
