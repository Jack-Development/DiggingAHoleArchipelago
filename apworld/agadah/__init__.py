from typing import Any

from BaseClasses import CollectionState, Item, ItemClassification, Location, Region, Tutorial
from worlds.AutoWorld import WebWorld, World
from worlds.LauncherComponents import Component, Type, components, launch

from .data import (DEPTHS, FILLER, GAME, ITEM_IDS, LOCATION_IDS, ORES, SHOP_NAMES, TRAP, UPGRADES, VERSION)
from .options import AGADAHOptions


def run_client(*args: str) -> None:
    from .client import main
    launch(main, name="AGADAHClient", args=args)


components.append(Component("A Game About Digging A Hole Client", func=run_client,
                            component_type=Type.CLIENT, game_name=GAME, supports_uri=True))


class AGADAHItem(Item):
    game = GAME


class AGADAHLocation(Location):
    game = GAME


class AGADAHWeb(WebWorld):
    theme = "dirt"
    tutorials = [Tutorial("Setup Guide", "How to set up A Game About Digging A Hole for Archipelago.",
                          "English", "setup_en.md", "setup/en", ["Jack Shilton"])]


class AGADAHWorld(World):
    """Buy a house, dig a hole in the garden, find out what is at the bottom."""
    game = GAME
    web = AGADAHWeb()
    options_dataclass = AGADAHOptions
    options: AGADAHOptions
    item_name_to_id = ITEM_IDS
    location_name_to_id = LOCATION_IDS
    item_name_groups = {"Upgrades": {name for _, name, _ in UPGRADES}}
    location_name_groups = {
        "Shop": {n for n in LOCATION_IDS if n.startswith("Shop: ")},
        "Depth": {n for n in LOCATION_IDS if n.startswith("Reach ")},
        "Loot": {n for n in LOCATION_IDS if n.startswith(("Moneybag", "Cave Crate"))},
        "Ores": {f"First {o}" for o in ORES},
    }

    # items
    def create_item(self, name: str) -> AGADAHItem:
        if name in self.item_name_groups["Upgrades"]:
            cls = ItemClassification.progression
        elif name == TRAP[0]:
            cls = ItemClassification.trap
        else:
            cls = ItemClassification.filler
        return AGADAHItem(name, cls, self.item_name_to_id[name], self.player)

    def get_filler_item_name(self) -> str:
        if self.random.randrange(100) < self.options.trap_percentage:
            return TRAP[0]
        return self.random.choices(list(FILLER), weights=[w for _, w in FILLER.values()])[0]

    def create_items(self) -> None:
        start = 1 if self.options.starting_unlocks else 0
        for _, name, _ in UPGRADES:
            for _ in range(start):
                self.multiworld.push_precollected(self.create_item(name))
        pool = [self.create_item(name) for _, name, count in UPGRADES for _ in range(count - start)]
        while len(pool) < len(self.location_name_to_id):
            pool.append(self.create_filler())
        self.multiworld.itempool += pool

    # logic
    def owns(self, state: CollectionState, key: str, level: int) -> bool:
        """Upgrade levels must be unlocked by items and then paid for."""
        name = {k: n for k, n, _ in UPGRADES}[key]
        return state.has(name, self.player, level) and self.can_afford(state, level)

    def can_dig(self, state: CollectionState, metres: int) -> bool:
        """The game shrinks each scoop past a tool-dependent depth: 23m (levels 0-2), 45m, 74m, 119m, 148m."""
        if metres <= 10:
            return True
        if metres <= 20:
            return self.owns(state, "Drill", 1) and self.owns(state, "Battery", 1)
        if metres <= 45:
            return (self.owns(state, "Drill", 3) and self.owns(state, "Battery", 2)
                    and self.owns(state, "Inventory", 1))
        if metres <= 70:
            return (self.owns(state, "Drill", 4) and self.owns(state, "Battery", 3)
                    and self.owns(state, "Jetpack", 1) and self.owns(state, "Inventory", 2))
        return (self.owns(state, "Drill", 5) and self.owns(state, "Battery", 4)
                and self.owns(state, "Jetpack", 3) and self.owns(state, "Inventory", 3))

    def can_afford(self, state: CollectionState, level: int) -> bool:
        """Prices are about $5, $30, $100, $300, $600 and $1500."""
        if level <= 2:
            return True
        if level == 3:
            return self.can_dig(state, 20)
        if level == 4:
            return self.can_dig(state, 40)
        if level == 5:
            return self.can_dig(state, 60)
        return self.can_dig(state, 80)

    def create_regions(self) -> None:
        garden = Region("Menu", self.player, self.multiworld)
        self.multiworld.regions.append(garden)
        garden.add_locations(self.location_name_to_id, AGADAHLocation)

        def dig(name: str, metres: int) -> None:
            self.get_location(name).access_rule = lambda state: self.can_dig(state, metres)

        for key, _, count in UPGRADES:
            for tier in range(1, count + 1):
                self.get_location(f"Shop: {SHOP_NAMES[key]} Upgrade {tier}").access_rule = \
                    lambda state, key=key, tier=tier: self.owns(state, key, tier)
        # Ore layers start at about 30m (gold), 52m (platinum) and 63m (diamond).
        dig("First Silver", 20)
        dig("First Gold", 40)
        dig("First Platinum", 60)
        dig("First Diamond", 70)
        for depth in DEPTHS:
            dig(f"Reach {depth}m", depth)
        # Key 1 is buried at 15-23m, key 2 at 38-47m.
        dig("Buried Key 1", 20)
        dig("Garage Chest Lock 1", 20)
        dig("Buried Key 2", 45)
        dig("Garage Chest Lock 2", 45)
        # Numbered in the order they are opened, so number k needs the depth of the k-th shallowest:
        # moneybags at 7m, 39-44m and 69-70m, crates at 31-39m and 54-62m.
        dig("Moneybag 2", 45)
        dig("Moneybag 3", 70)
        dig("Cave Crate 1", 45)
        dig("Cave Crate 2", 70)

        treasure = AGADAHLocation(self.player, "Treasure at the Bottom", None, garden)
        treasure.place_locked_item(AGADAHItem("Treasure", ItemClassification.progression, None, self.player))
        treasure.access_rule = lambda state: self.can_dig(state, 115)
        garden.locations.append(treasure)
        self.multiworld.completion_condition[self.player] = lambda state: state.has("Treasure", self.player)

    def fill_slot_data(self) -> dict[str, Any]:
        return {
            "version": VERSION,
            "death_link": self.options.death_link.value,
            "options": self.options.as_dict("starting_unlocks"),
        }

    # Universal Tracker: regenerate from slot data, no yaml needed
    ut_can_gen_without_yaml = True

    @staticmethod
    def interpret_slot_data(slot_data: dict[str, Any]) -> dict[str, Any]:
        return slot_data

    def generate_early(self) -> None:
        passthrough = getattr(self.multiworld, "re_gen_passthrough", {}).get(self.game)
        if passthrough:
            options = passthrough.get("options", {})
            self.options.starting_unlocks.value = int(options.get("starting_unlocks", 1))
