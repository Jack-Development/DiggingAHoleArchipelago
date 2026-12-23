from dataclasses import dataclass

from Options import DeathLink, DefaultOnToggle, PerGameCommonOptions, Range


class StartingUnlocks(DefaultOnToggle):
    """Start with the first upgrade of each kind unlocked in the shop (you still have to buy it).
    Without this, the whole shop is locked at the start and the first metres are slow."""
    display_name = "Starting Unlocks"


class TrapPercentage(Range):
    """Percentage of filler items replaced by Battery Drain Traps."""
    display_name = "Trap Percentage"
    range_start = 0
    range_end = 50
    default = 0


class AGADAHDeathLink(DeathLink):
    """When you die, everyone else with DeathLink dies, and the other way round.
    Running out of battery counts as dying. Can be switched with /deathlink in the client."""


@dataclass
class AGADAHOptions(PerGameCommonOptions):
    starting_unlocks: StartingUnlocks
    trap_percentage: TrapPercentage
    death_link: AGADAHDeathLink
