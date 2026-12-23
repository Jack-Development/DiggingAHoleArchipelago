"""The PopTracker pack must match the world."""
import itertools
import json
import os
import re
import sys

import pytest

import build
import make_tracker

lupa = pytest.importorskip("lupa.lua54")
PACK = build.ROOT / "poptracker"


def test_generated_files_are_up_to_date():
    for path, text in make_tracker.build().items():
        assert (PACK / path).read_text(encoding="utf-8") == text, f"run tools/make_tracker.py ({path})"


def test_every_location_has_a_marker():
    data = make_tracker.load_data()
    sections = {f"@{marker['name']}/{section['name']}" for marker in
                json.loads((PACK / "locations/locations.json").read_text()) for section in marker["sections"]}
    ids = dict(re.findall(r'\[(\d+)\] = "(@[^"]+)"', (PACK / "scripts/ids.lua").read_text()))
    assert {int(i) for i in ids} == set(data.LOCATION_IDS.values())
    assert set(ids.values()) | {"@Treasure at the Bottom/Goal"} == sections


def test_logic_matches_the_world():
    """Compares every location in every possible set of upgrades (7^4 states)."""
    ap = os.environ.get("ARCHIPELAGO_PATH")
    if not ap:
        pytest.skip("set ARCHIPELAGO_PATH to a checkout that has the world in worlds/agadah")
    sys.path.insert(0, ap)
    from test.general import setup_solo_multiworld
    from worlds.agadah import AGADAHWorld, UPGRADES
    multiworld = setup_solo_multiworld(AGADAHWorld)
    lua = lupa.LuaRuntime()
    lua.execute("have = {}; Tracker = {ProviderCountForCode = function(_, code) return have[code] or 0 end}")
    lua.execute((PACK / "scripts/logic.lua").read_text())
    g = lua.globals()
    ids = {path: int(i) for i, path in re.findall(r'\[(\d+)\] = "(@[^"]+)"', (PACK / "scripts/ids.lua").read_text())}
    rules = []
    for marker in json.loads((PACK / "locations/locations.json").read_text()):
        for section in marker["sections"]:
            number = ids.get(f"@{marker['name']}/{section['name']}")
            name = AGADAHWorld.location_id_to_name[number] if number else "Treasure at the Bottom"
            function, *args = section["access_rules"][0].removeprefix("$").split("|")
            rules.append((multiworld.get_location(name, 1), g[function], args))
    assert len(rules) == len(ids) + 1
    from BaseClasses import CollectionState
    for counts in itertools.product(range(7), repeat=4):
        state = CollectionState(multiworld)
        for (key, item, _), count in zip(UPGRADES, counts):
            state.prog_items[1][item] = count
            g.have[make_tracker.CODES[key]] = count
        for location, function, args in rules:
            assert bool(function(*args)) == location.access_rule(state), (location.name, counts)
