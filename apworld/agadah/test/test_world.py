from test.bases import WorldTestBase


class AGADAHTestBase(WorldTestBase):
    game = "A Game About Digging A Hole"


class TestDefault(AGADAHTestBase):
    def test_goal_needs_the_digging_tool(self) -> None:
        self.collect_all_but(["Progressive Digging Tool", "Treasure"])
        self.assertBeatable(False)
        self.collect_by_name("Progressive Digging Tool")
        self.assertTrue(self.can_reach_location("Treasure at the Bottom"))

    def test_first_shop_levels_are_open(self) -> None:
        self.assertTrue(self.can_reach_location("Shop: Digging Tool Upgrade 1"))
        self.assertFalse(self.can_reach_location("Shop: Digging Tool Upgrade 2"))

    def test_shop_needs_every_level_in_order(self) -> None:
        self.collect(self.get_items_by_name("Progressive Jetpack")[:1])
        self.assertTrue(self.can_reach_location("Shop: Jetpack Upgrade 2"))
        self.assertFalse(self.can_reach_location("Shop: Jetpack Upgrade 3"))


class TestLockedShop(AGADAHTestBase):
    options = {"starting_unlocks": False}

    def test_shop_starts_locked(self) -> None:
        self.assertFalse(self.can_reach_location("Shop: Digging Tool Upgrade 1"))


class TestTraps(AGADAHTestBase):
    options = {"trap_percentage": 50}
