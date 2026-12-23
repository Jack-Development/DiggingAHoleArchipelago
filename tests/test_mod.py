"""Runs the real Lua mod against a stand-in for the game (game_stub.lua)."""
import pytest

import build
from make_tracker import load_data

lupa = pytest.importorskip("lupa.lua54")
DATA = load_data()
MOD = build.ROOT / "mod/AGADAHArchipelago/Scripts"
VARS = ["LVL_Drill", "LVL_Inventory", "LVL_Battery", "LVL_Jetpack"]
DRILL, INVENTORY, BATTERY, JETPACK = (DATA.BASE + i for i in range(1, 5))
START = [DRILL, INVENTORY, BATTERY, JETPACK]


class Game:
    def __init__(self, folder):
        self.folder = folder
        self.server = {"items": [], "checked": [], "session": "seed_0_1"}
        self.extra = {}
        self.boot()

    def boot(self):
        self.lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(f'package.path = "{MOD.as_posix()}/?.lua;" .. package.path')
        self.lua.execute((build.ROOT / "tests/game_stub.lua").read_text())
        self.g = self.lua.globals()
        self.g.dofile((MOD / "main.lua").as_posix())

    def new_game(self, **values):
        self.p = self.g.new_player()
        for key, value in values.items():
            self.p[key] = value
        self.run(5)
        return self.p

    def send(self, **changes):
        self.server |= changes
        lines = ["v=1", f"session={self.server['session']}", "connected=1",
                 "items=" + ",".join(map(str, self.server["items"])),
                 "checked=" + ",".join(map(str, self.server["checked"]))]
        lines += [f"{k}={v}" for k, v in self.extra.items()] + ["end=1"]
        (self.folder / "ap_to_game.txt").write_text("\n".join(lines) + "\n")

    def run(self, seconds):
        self.g.run(seconds)

    def out(self):
        text = (self.folder / "game_to_ap.txt").read_text()
        assert text.endswith("end=1\n")
        return dict(line.split("=", 1) for line in text.splitlines())

    def checks(self):
        names = {v: k for k, v in DATA.LOCATION_IDS.items()}
        return {names[int(x)] for x in self.out()["checks"].split(",") if x}

    def log(self):
        return "".join(self.g.LOG.values())

    def shop(self):
        self.g.open_shop()
        self.run(0.5)


@pytest.fixture
def game(tmp_path, monkeypatch):
    monkeypatch.setenv("AGADAH_BRIDGE_DIR", str(tmp_path))
    game = Game(tmp_path)
    game.send(items=START)
    yield game
    assert "ERROR" not in game.log()
    assert "turned off" not in game.log() and "Plain lock text" not in game.log()


def test_new_game_binds_and_reports(game):
    game.new_game()
    assert game.out()["note"] == "Playing."
    assert game.checks() == set()


def test_save_from_before_the_slot_is_refused(game):
    p = game.new_game(LVL_Drill=3, **{"1stGold": True})
    assert "New Game" in game.out()["note"]
    assert game.checks() == set() and p.LVL_Drill == 3


def test_buying_gives_the_upgrade_and_the_check_then_locks(game):
    p = game.new_game(Money=1000)
    game.shop()
    assert "[LOCK]" not in game.g.row("LVL_Drill")
    assert game.g.buy("LVL_Drill")
    game.run(0.6)
    assert p.LVL_Drill == 1 and game.checks() == {"Shop: Digging Tool Upgrade 1"}
    row = game.g.row("LVL_Drill")
    assert "Locked!<1.00,1.00,1.00> / Progressive Digging Tool<0.62,0.25,1.00>" in row and "[LOCK]" in row
    assert row.startswith("button | {") and "spacer" in row  # nothing in the row moved or got lost
    assert not game.g.buy("LVL_Drill")

    game.send(items=START + [DRILL])
    game.run(1)
    assert "[no lock]" in game.g.row("LVL_Drill")
    assert game.g.buy("LVL_Drill") and p.LVL_Drill == 2


def test_click_before_the_padlock_is_drawn_is_refunded(game):
    p = game.new_game(Money=1000)
    game.shop()
    game.g.buy("LVL_Battery")
    game.run(0.6)
    money = p.Money
    p.RefUpgradesUI.RefreshUpgradesUI()  # the game redraws and enables the button by itself
    assert game.g.buy("LVL_Battery")
    game.run(0.6)
    assert (p.LVL_Battery, p.Money, p.MaxBatteryCapacity) == (1, money, 200)
    assert "Shop: Battery Upgrade 2" not in game.checks()


def test_world_checks_and_goal(game):
    p = game.new_game()
    p["1stStone"], p["1stSilver"], p.KeyAmount, p.KeyUsed = True, True, 2, 1
    game.g.G.z = -1500
    game.run(1)
    assert game.checks() == {"First Stone", "First Silver", "Buried Key 1", "Buried Key 2", "Garage Chest Lock 1",
                             "Reach 10m", "Reach 20m"}
    assert game.out()["goal"] == "0"
    p["CrateOpened?"] = True
    game.run(1)
    assert game.out()["goal"] == "1"


def test_filler_is_given_once_even_after_a_crash(game):
    game.send(items=START + [DATA.ITEM_IDS["Wad of Cash ($200)"], DATA.ITEM_IDS["Dynamite x2"]])
    p = game.new_game()
    assert (p.Money, p.DynamiteAmount) == (200, 2)
    game.boot()
    p = game.new_game(Money=200, DynamiteAmount=2)
    assert (p.Money, p.DynamiteAmount) == (200, 2) and game.out()["note"] == "Playing."


def test_checks_survive_a_crash(game):
    p = game.new_game()
    p["1stStone"] = True
    game.run(1)
    game.boot()
    game.new_game()
    assert "First Stone" in game.checks()


def test_battery_trap(game):
    p = game.new_game()
    game.send(items=START + [DATA.ITEM_IDS["Battery Drain Trap"]])
    game.run(1)
    assert p.CurBatteryLevel == 25


def test_loot_boxes_hold_checks(game):
    game.extra = {f"box{DATA.LOCATION_IDS['Moneybag 1']}": "Hookshot for Bob"}
    game.send()
    p = game.new_game()
    game.g.open_box(0)
    game.run(0.2)
    assert p.RefUICrate.TextBlock_313.t == "Moneybag\nHookshot for Bob"
    game.g.take_box()
    game.run(0.2)
    game.g.open_box(1000)
    game.run(0.2)
    game.g.take_box()
    game.run(1)
    assert p.Money == 0 and game.checks() == {"Moneybag 1", "Cave Crate 1"}


def test_missing_third_moneybag_is_released(game):
    game.new_game()
    for _ in range(2):
        game.g.open_box(0)
        game.run(0.2)
        game.g.take_box()
        game.run(1)
    assert "Moneybag 3" not in game.checks()
    game.run(65)
    assert "Moneybag 3" in game.checks()


def test_own_death_is_reported(game):
    p = game.new_game()
    assert game.out()["death"] == "0"
    p.Die(p)
    game.run(1)
    assert game.out()["death"] != "0"


def test_deathlink_kills_once_and_is_not_sent_back(game):
    p = game.new_game()
    game.extra = {"kill": "17000|DeathLink: Bob fell"}
    game.send()
    p.UISellOpen = True
    game.run(2)
    assert not p.deaths  # waits until the menu is closed
    p.UISellOpen = False
    game.run(1)
    assert p.deaths == 1 and p.CurHealth == 0
    p.dead = False  # respawned
    game.run(3)
    assert p.deaths == 1 and game.out()["death"] == "0"
    p.Die(p)
    game.run(1)
    assert game.out()["death"] != "0"


def test_old_deathlink_is_ignored_on_start(game):
    game.extra = {"kill": "17000|DeathLink: old news"}
    game.send()
    p = game.new_game()
    game.run(2)
    assert not p.deaths


def test_half_written_file_is_ignored(game):
    game.new_game()
    path = game.folder / "ap_to_game.txt"
    path.write_text(path.read_text().replace("end=1\n", ""))
    game.run(1)
    assert game.out()["note"] == "Playing."
