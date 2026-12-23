# A Game About Digging A Hole Archipelago Randomizer

![A Game About Digging A Hole](docs/banner.png)

An [A Game About Digging A Hole](https://store.steampowered.com/app/3244220/) mod for
[the Archipelago multi-game randomizer system](https://archipelago.gg/).

## What is an Archipelago randomizer?

Archipelago shuffles the items of several games into each other. You dig up a moneybag and find your friend's
Hookshot in it. They open a chest in *Ocarina of Time* and your battery upgrade is inside. Everyone plays their own
game, and everyone needs the others to finish. You can also play it alone.

### What this mod changes

The shop is locked. To buy the next upgrade for your shovel, bag, battery or jetpack, somebody first has to find the
item that unlocks it.

There are 52 checks, which are the places where items can be hidden:

- **Shop upgrades (24):** six levels each of digging tool, inventory, battery and jetpack
- **Depth (11):** every 10 m, down to 110 m
- **Ores (8):** the first one of each kind
- **Moneybags and cave crates (5):** they hold an item instead of cash
- **Keys (4):** the two buried keys and the two locks on the garage chest

Other players can send you:

- **Shop unlocks:** Progressive Digging Tool, Progressive Inventory, Progressive Battery and Progressive Jetpack
- **Cash:** $50, $200 or $750
- **Dynamite**
- **Lamps**
- **Battery Drain Trap** (Only if traps are enabled)

All checks are released when the final treasure is opened at the bottom of the hole.

## Installation

### Prerequisites

- A Game About Digging A Hole on Steam
- [Archipelago](https://github.com/ArchipelagoMW/Archipelago/releases) 0.6.4 or newer
- `agadah.apworld` and `AGADAHArchipelago-x.y.z.zip` from the [latest release](../../releases/latest)

### Archipelago setup

1. Double-click `agadah.apworld`.
2. Restart the Archipelago Launcher.

### Game setup

1. Unzip `AGADAHArchipelago-x.y.z.zip` anywhere.
2. Run `install.bat`. It finds the game through Steam, downloads [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 4.0.0
   from its official release and adds the mod.

<details>
<summary>I would rather install it by hand</summary>

1. Unzip `UE4SS_v4.0.0.zip` into `DiggingGame\Binaries\Win64` in the game's folder.
2. In `ue4ss\UE4SS-settings.ini`, set `MajorVersion = 5` and `MinorVersion = 5`.
3. Copy the `AGADAHArchipelago` folder into `ue4ss\Mods`.

</details>

To uninstall, delete `dwmapi.dll` and the `ue4ss` folder from `DiggingGame\Binaries\Win64`.

## Playing

1. In the Launcher, open **A Game About Digging A Hole Client** and connect to your room.
2. Start the game and choose **New Game**.
3. The client says "Playing." when everything is connected.

Leave the client open while you play. If it closes, your checks are kept and sent when it is back.

<details>
<summary>I have never used Archipelago before. How do I make a multiworld?</summary>

1. In the Launcher, click **Generate Template Options**. A folder with yaml files opens.
2. Copy `A Game About Digging A Hole.yaml` into Archipelago's `Players` folder. Open it in a text editor and set your
   name and options. If friends are playing, add their yaml files too.
3. Click **Generate** in the Launcher. A zip file that starts with `AP_` appears in the `output` folder.
4. Upload that zip to [archipelago.gg](https://archipelago.gg/uploads) and create a room, or click **Host** in the
   Launcher to run it on your own computer. In that case the address is `localhost:38281`.

</details>

## Options

These go in your yaml:

- `starting_unlocks` (on by default): the first upgrade of each kind is unlocked from the start. You still have to
  buy it.
- `trap_percentage` (0 by default, up to 50): how much of the filler is replaced by traps that drain your battery.
- `death_link` (off by default): when you die, so does everyone else who has it on, and the other way round. Running
  out of battery counts. Type `/deathlink` in the client to switch it while playing.

## Tracker support

### PopTracker

<img src="docs/tracker.png" alt="The PopTracker map of the hole" width="380">

Shows every check on a map of the hole and updates while you play. Green means you can reach it now.

1. Put `agadah-poptracker-x.y.z.zip` from the [latest release](../../releases/latest) into
   [PopTracker](https://github.com/black-sliver/PopTracker)'s `packs` folder.
2. Load the pack, click **AP** at the top and enter the same address and name as in the client.

### Universal Tracker

[Universal Tracker](https://github.com/FarisTheAncient/Archipelago/releases) works too, without a yaml. If it is
installed, the client also gets a tracker tab.

## Known issues

- In some worlds the game never finds a place for the third moneybag. Its check is sent on its own once you have
  opened the other two and none are left.
- If the game crashes, one-time items such as cash that arrived after your last save are not given again.

## Something's not working!

Type `/game` in the client to see whether it can reach the game. If that does not help,
[open an issue](../../issues) and attach these two files:

- `UE4SS.log` from `DiggingGame\Binaries\Win64\ue4ss`
- the newest `AGADAHClient` file from Archipelago's `logs` folder

Want to change something yourself? See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Ben (DoubleBee), Cyberwave and rokaplay for the game. This is an unofficial fan project.
- The [Archipelago](https://github.com/ArchipelagoMW/Archipelago), [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS),
  [PopTracker](https://github.com/black-sliver/PopTracker) and
  [Universal Tracker](https://github.com/FarisTheAncient/Archipelago) teams.

The code is released under the [MIT License](LICENSE).
