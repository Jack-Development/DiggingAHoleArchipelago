"""Bridge between an Archipelago server and the UE4SS Lua mod.

Both sides exchange two small text files in %LOCALAPPDATA%/AGADAH_Archipelago:
  ap_to_game.txt  written here, read by the mod
  game_to_ap.txt  written by the mod, read here
Each file is "key=value" lines and ends in "end=1", so a half-written file is ignored.
"""
import asyncio
import os
import re
import time
from pathlib import Path

import Utils
from CommonClient import ClientCommandProcessor, get_base_parser, gui_enabled, handle_url_arg, logger, server_loop
from NetUtils import ClientStatus

try:  # adds a tracker tab when Universal Tracker is installed
    from worlds.tracker.TrackerClient import TrackerCommandProcessor as BaseCommands, TrackerGameContext as BaseContext
    tracker_loaded = True
except ImportError:
    from CommonClient import CommonContext as BaseContext
    BaseCommands = ClientCommandProcessor
    tracker_loaded = False

from .data import BOX_IDS, GAME, LOCATION_IDS, VERSION


def bridge_dir() -> Path:
    override = os.environ.get("AGADAH_BRIDGE_DIR")
    if override:
        path = Path(override)
    else:
        path = Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "AGADAH_Archipelago"
    path.mkdir(parents=True, exist_ok=True)
    return path


def item_kind(flags: int) -> str:
    """Colour letter the mod uses for an item: progression, useful, trap or filler."""
    return "a" if flags & 0b001 else "x" if flags & 0b100 else "u" if flags & 0b010 else "f"


def parse(text: str) -> dict[str, str] | None:
    lines = text.splitlines()
    if not lines or lines[-1].strip() != "end=1":
        return None
    return dict(line.split("=", 1) for line in lines if "=" in line)


class AGADAHCommands(BaseCommands):
    def _cmd_game(self) -> None:
        """Show whether the game is running with the mod."""
        logger.info(self.ctx.game_status_text())

    def _cmd_deathlink(self) -> None:
        """Turn DeathLink on or off for this session."""
        enabled = "DeathLink" not in self.ctx.tags
        Utils.async_start(self.ctx.update_death_link(enabled), name="Update DeathLink")
        logger.info(f"DeathLink is now {'on' if enabled else 'off'}.")


class AGADAHContext(BaseContext):
    game = GAME
    tags = {"AP"}
    command_processor = AGADAHCommands
    items_handling = 0b111
    want_slot_data = True

    def __init__(self, server_address: str | None, password: str | None) -> None:
        super().__init__(server_address, password)
        self.tags = {"AP"}
        self.dir = bridge_dir()
        self.room_seed = ""
        self.wrong_version = False
        self.messages: list[tuple[int, str]] = []
        self.next_message = int(time.time() * 10)
        self.last_written = ""
        self.last_heartbeat = ""
        self.last_seen = 0.0
        self.game_alive = False
        self.game_note = ""
        self.kill = ""
        self.last_death = ""

    async def server_auth(self, password_requested: bool = False) -> None:
        if password_requested and not self.password:
            await super().server_auth(password_requested)
        await self.get_username()
        await self.send_connect(game=self.game)

    def make_gui(self):
        ui = super().make_gui()
        ui.base_title = "A Game About Digging A Hole Client"
        return ui

    @property
    def session(self) -> str:
        if not self.room_seed or self.slot is None or self.wrong_version:
            return ""
        return re.sub(r"[^A-Za-z0-9]", "", self.room_seed) + f"_{self.team}_{self.slot}"

    def game_status_text(self) -> str:
        if not self.game_alive:
            return "The game is not talking to this client. Is it running with the mod installed?"
        return f"The game is connected. {self.game_note}".strip()

    def on_deathlink(self, data: dict) -> None:
        super().on_deathlink(data)
        reason = data.get("cause") or f"{data.get('source', 'Someone')} died"
        self.kill = f"{int(time.time() * 10)}|DeathLink: " + re.sub(r"[\t\r\n]", " ", reason)

    def on_package(self, cmd: str, args: dict) -> None:
        super().on_package(cmd, args)
        if cmd == "RoomInfo":
            self.room_seed = str(args["seed_name"])
        elif cmd == "Connected":
            self.wrong_version = args.get("slot_data", {}).get("version") != VERSION
            if self.wrong_version:
                logger.error("This multiworld was generated with a different version of agadah.apworld. "
                             "Generate a new one with the version you have installed now.")
            else:
                Utils.async_start(self.update_death_link(bool(args["slot_data"].get("death_link"))))
                # look inside the moneybags and crates, to show their contents when opened
                Utils.async_start(self.send_msgs([{"cmd": "LocationScouts", "locations": BOX_IDS}]))

    def on_print_json(self, args: dict) -> None:
        super().on_print_json(args)
        if args.get("type") == "ItemSend" and self.slot is not None:
            item = args["item"]
            mine, received = self.slot_concerns_self(item.player), self.slot_concerns_self(args["receiving"])
            if mine or received:
                item_part = item_kind(item.flags) + self.item_names.lookup_in_slot(item.item, args["receiving"])
                finder = "p" + self.player_names[item.player]
                receiver = "p" + self.player_names[args["receiving"]]
                if item.player == args["receiving"]:
                    parts = [receiver, "tfound", item_part]
                elif received:
                    parts = [receiver, "treceived", item_part, "tfrom", finder]
                else:
                    parts = ["tSent", item_part, "tto", receiver]
                self.next_message += 1
                # one letter for the colour, then the text; parts are separated by a tab
                self.messages.append((self.next_message, "\t".join(re.sub(r"[\t\r\n]", " ", x) for x in parts)))
                del self.messages[:-10]

    def write_state(self) -> None:
        if not self.session:
            return
        connected = bool(self.server and self.server.socket and not self.server.socket.closed)
        lines = ["v=1", f"session={self.session}", f"connected={int(connected)}",
                 "items=" + ",".join(str(i.item) for i in self.items_received),
                 "checked=" + ",".join(map(str, sorted(self.checked_locations)))]
        lines += [f"msg{i}={number}|{text}" for i, (number, text) in enumerate(self.messages)]
        for location in BOX_IDS:
            if location in self.locations_info:
                item = self.locations_info[location]
                name = self.item_names.lookup_in_slot(item.item, item.player)
                text = name if item.player == self.slot else f"{name} for {self.player_names[item.player]}"
                lines.append(f"box{location}=" + re.sub(r"[\r\n]", " ", text))
        if self.kill:
            lines.append(f"kill={self.kill}")
        content = "\n".join(lines + ["end=1"]) + "\n"
        if content == self.last_written:
            return
        target, temp = self.dir / "ap_to_game.txt", self.dir / "ap_to_game.tmp"
        try:
            temp.write_text(content, encoding="utf-8", newline="\n")
            os.replace(temp, target)
        except OSError:  # the mod has the file open right now; retried on the next pass
            return
        self.last_written = content

    async def read_game(self) -> None:
        try:
            data = parse((self.dir / "game_to_ap.txt").read_text(encoding="utf-8", errors="replace"))
        except OSError:
            data = None
        now = time.monotonic()
        if data and data.get("hb") != self.last_heartbeat:
            first = not self.last_heartbeat
            self.last_heartbeat = data.get("hb", "")
            if not first:  # the first value may be left over from an earlier run
                self.last_seen = now
        alive = bool(self.last_seen) and now - self.last_seen < 10
        note = data.get("note", "") if data else self.game_note
        if alive != self.game_alive or (alive and note != self.game_note):
            self.game_alive, self.game_note = alive, note
            logger.info(self.game_status_text() if alive else "Lost contact with the game.")
        if not data or not self.session or data.get("session") != self.session:
            return
        if not self.server or not self.server.socket or self.server.socket.closed:
            return
        valid = set(LOCATION_IDS.values())
        found = {int(x) for x in data.get("checks", "").split(",") if x.isdigit()} & valid
        new = found - self.checked_locations - self.locations_checked
        if new:
            self.locations_checked |= new
            await self.send_msgs([{"cmd": "LocationChecks", "locations": sorted(new)}])
        death = data.get("death", "0")
        if death != self.last_death:
            if self.last_death and death != "0" and "DeathLink" in self.tags:
                await self.send_death(f"{self.player_names[self.slot]} died in the hole")
            self.last_death = death  # the first value may be from before this client was started
        if data.get("goal") == "1" and not self.finished_game:
            self.finished_game = True
            await self.send_msgs([{"cmd": "StatusUpdate", "status": ClientStatus.CLIENT_GOAL}])


async def bridge_loop(ctx: AGADAHContext) -> None:
    while not ctx.exit_event.is_set():
        try:
            ctx.write_state()
            await ctx.read_game()
        except Exception:
            logger.exception("Problem in the game bridge")
        await asyncio.sleep(0.25)


def main(*args: str) -> None:
    Utils.init_logging("AGADAHClient", exception_logger="Client")

    async def run() -> None:
        parser = get_base_parser(description="A Game About Digging A Hole client")
        parser.add_argument("--name", default=None, help="Slot name")
        parser.add_argument("url", nargs="?", help="Archipelago connection url")
        parsed = handle_url_arg(parser.parse_args(args), parser=parser)
        ctx = AGADAHContext(parsed.connect, parsed.password)
        ctx.auth = parsed.name
        ctx.server_task = asyncio.create_task(server_loop(ctx), name="server loop")
        if tracker_loaded:
            ctx.run_generator()
        if gui_enabled:  # already False when --nogui was passed
            ctx.run_gui()
        ctx.run_cli()
        bridge = asyncio.create_task(bridge_loop(ctx), name="game bridge")
        await ctx.exit_event.wait()
        bridge.cancel()
        await ctx.shutdown()

    import colorama
    colorama.just_fix_windows_console()
    asyncio.run(run())
    colorama.deinit()
