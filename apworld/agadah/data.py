"""Ids and tables shared by the world and the client.

The Lua mod (AGADAHArchipelago/Scripts/main.lua) uses the same numbers.
"""
GAME = "A Game About Digging A Hole"
BASE = 7_340_000
VERSION = 2  # of the rules shared by the world, the client and the mod

# key, display name, number of shop levels. Order matters: it defines ids.
UPGRADES = [
    ("Drill", "Progressive Digging Tool", 6),
    ("Inventory", "Progressive Inventory", 6),
    ("Battery", "Progressive Battery", 6),
    ("Jetpack", "Progressive Jetpack", 6),
]
SHOP_NAMES = {
    "Drill": "Digging Tool", "Inventory": "Inventory", "Battery": "Battery",
    "Jetpack": "Jetpack",
}
ORES = ["Stone", "Coal", "Iron", "Copper", "Silver", "Gold", "Platinum", "Diamond"]
DEPTHS = list(range(10, 111, 10))  # metres on the in-game depth meter

FILLER = {  # name: (id offset, weight)
    "Pocket Change ($50)": (11, 30),
    "Wad of Cash ($200)": (12, 25),
    "Bag of Money ($750)": (13, 8),
    "Dynamite x2": (14, 20),
    "Lamps x3": (15, 17),
}
TRAP = ("Battery Drain Trap", 21)

ITEM_IDS = {name: BASE + 1 + i for i, (_, name, _) in enumerate(UPGRADES)}
ITEM_IDS.update({name: BASE + off for name, (off, _) in FILLER.items()})
ITEM_IDS[TRAP[0]] = BASE + TRAP[1]

LOCATION_IDS: dict[str, int] = {}
for _c, (_key, _, _n) in enumerate(UPGRADES):
    for _t in range(1, _n + 1):
        LOCATION_IDS[f"Shop: {SHOP_NAMES[_key]} Upgrade {_t}"] = BASE + 1000 + _c * 10 + _t
for _i, _ore in enumerate(ORES):
    LOCATION_IDS[f"First {_ore}"] = BASE + 1100 + _i + 1
for _d in DEPTHS:
    LOCATION_IDS[f"Reach {_d}m"] = BASE + 1200 + _d // 10
for _k in (1, 2):
    LOCATION_IDS[f"Buried Key {_k}"] = BASE + 1300 + _k
    LOCATION_IDS[f"Garage Chest Lock {_k}"] = BASE + 1310 + _k
# Exactly this many exist in every new game (3 inside the plot, 1 in each of the 2 side caves).
MONEYBAGS, CRATES = 3, 2
for _k in range(1, MONEYBAGS + 1):
    LOCATION_IDS[f"Moneybag {_k}"] = BASE + 1400 + _k
for _k in range(1, CRATES + 1):
    LOCATION_IDS[f"Cave Crate {_k}"] = BASE + 1410 + _k
BOX_IDS = [i for n, i in LOCATION_IDS.items() if n.startswith(("Moneybag", "Cave Crate"))]
