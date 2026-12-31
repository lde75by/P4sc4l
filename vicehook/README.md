# P4sc4l v0.2 — ViceHook integration preview

This is a direct ViceHook Lua mod for offline GTA VI story mode on the documented Xbox Series 1.0.2.1 build under a supported PC runtime layer. No C# runtime or mod menu is required for this Lua edition. It uses ViceHook's actual documented SDK calls, but has **not been tested inside GTA VI**. The C# v0.1 simulator remains in the repository.

## Install on Windows

1. Back up your game save. Install ViceHook from its [official releases](https://github.com/0x000NULL/vicehook/releases). Use 0.33.0 or later with ViceLua.asi (0.37.0 is a documented reference version). This project does not distribute ViceHook, game files, or a runtime layer.
2. Download this repository ZIP. Extract the folder `vicehook/scripts/p4sc4l` into the `scripts` directory beside your installed ViceHook.dll and ViceLua.asi:
   ```text
   <your layer's mods folder>/
     ViceHook.dll
     ViceLua.asi
     scripts/
       p4sc4l/
         manifest.ini
         main.lua
         core.lua
         settings.json
         dialogue.en.json
   ```
3. Start offline story mode. Open the in-game phone and select the P4sc4l Preview tile. If the tile is missing or cannot be opened, press F9 (fallback, no ViceMenu dependency).
4. Select Call or Text, choose a business category and a demo location, and accept a **simulated** quote. No in-game cash is deducted.
5. After 30–60 in-game minutes, a native text-message card should appear. Open the preview app to read the saved message. Select Test alarm to simulate the single-use delay and five-hour cooldown; it does not affect any actual game alarms.

Default demo locations are fictional placeholders. Their IDs are not game business IDs. Optional tester-supplied x/y/z fields in settings can display native map markers; the preview chooser remains a list, not native map selection. Changes to `settings.json` take effect on reload. The two protagonists share one preview state file managed by ViceHook; it is not synchronized to individual game save slots.

Uninstall: close the game and remove only the p4sc4l script folder (back it up if you wish to keep the preview state).

## Test

From the repository root, run `lua vicehook/tests/run.lua` with Lua 5.4. The tests cover the pure Lua rules and the phone lifecycle through a mock implementation of the documented ViceHook API. The Linux runner `python3 vicehook/tests/run.py` uses installed liblua5.4 if the CLI is unavailable. The five tests passed in this development environment. The real game and ViceHook binary were not available here.

## Integration status

| Function | Status |
|---|---|
| Phone home app and alert pages | Documented ViceHook API; implemented, awaiting in-game test |
| Native Contacts entry / native call and text callbacks | Not implemented; native contact API is read-only in reviewed docs |
| Category filtering | Implemented |
| Native map markers | Documented API; optional tester coordinates |
| Actual business catalog and native map selection | Pending; no verified game IDs/selection binding |
| Native phone text card | Implemented with documented API; inbox stored separately in mod |
| BuckMe payment | Demo ledger only; no native debit demonstrated |
| Random preparation, single-use, delay, cooldown | Implemented in simulation, uses game clocks in adapter |
| Location-specific real alarm deferral | Pending; no verified hook. Does not manipulate wanted levels, police or real-world systems |
| Save slot integration | Pending; persistent mod-specific preview state only |
| Mission unlock | Configurable flag, no actual mission |

The preview intentionally does not write game memory, alter police or change game cash. No actual alarm-delay service is sold. There is no release claim of a fully functional GTA VI gameplay mod.

See [research](../docs/VICEHOOK_RESEARCH.md) for primary sources and outstanding work.
