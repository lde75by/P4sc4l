# ViceHook integration research — 31 December 2026

## Findings

ViceHook is a third-party, MIT-licensed offline story-mode hook for the documented Xbox Series game build 1.0.2.1 on compatible PC runtime layers. It loads native ASI plugins and scripts. The framework offers Lua 5.4 with ViceLua.asi, C++ via its SDK, and C# via the optional ViceHook.NET.asi and .NET 8. We selected Lua for this new game-facing preview because it runs without a compiled mod DLL or extra managed runtime. The earlier C# project is retained as a standalone reference.

First-party project docs:
- [ViceHook source and supported build](https://github.com/0x000NULL/vicehook)
- [ViceHook Lua runtime and manifest](https://projects.ethanaldrich.net/vicehook/wiki/lua-basics.html)
- [C# runtime](https://projects.ethanaldrich.net/vicehook/wiki/csharp.html)
- [Compatibility evidence](https://github.com/0x000NULL/vicehook/blob/main/docs/COMPAT.md)
- [Official API reference](https://projects.ethanaldrich.net/vicehook/api.html)

### Existing mods and techniques

- **Kerosene:** C++ plugins link against the ViceHook SDK for native calls, UI overlays, game data and script callbacks; the developers report runtime tests on specific builds. [Kerosene technical overview](https://kerosene.gg/research/modding/vicehook/), [addon examples](https://kerosene.gg/addons/).
- **VISE:** a separate loader with C/C++ and Luau support; its public release notes describe native phone call hooks and compatibility with other loaders. That is not equivalent to a verified ViceHook API for authoring new native contacts. [VISE release notes](https://github.com/letilav0/VISE/blob/main/docs/releases/v0.5.0.md).
- **Vice Mods packaging:** its ViceHook listing identifies IMZ Map Editor, Mission Moments Replay, and several other ASI mods as dependencies of its ViceHook package. This corroborates the ecosystem but not the internal implementation of each individual mod. [Listing](https://vicemods6.com/mods/opensource/vicehook).
- **Lua examples:** ViceHook's own public template and example phone app show the supported route to custom UI and tests without the game. [Lua template](https://github.com/0x000NULL/vicehook-lua-template).

### Mapping the requirements

- Phone: [phone contacts](https://projects.ethanaldrich.net/vicehook/api/lua/vh.phone.contacts.html) reads game contact records; no creation method verified. [Phone app](https://projects.ethanaldrich.net/vicehook/api/lua/vh.phone_app_add.html), [screen and selection](https://projects.ethanaldrich.net/vicehook/api/lua/vh.phone.show.html) and [alert](https://projects.ethanaldrich.net/vicehook/api/lua/vh.alert.open.html) allow a real in-game preview UI.
- Text: [phone text](https://projects.ethanaldrich.net/vicehook/api/lua/vh.phone.text.html) displays a native card but does not insert a native persistent conversation. The mod stores an inbox separately.
- Map: [marker_add](https://projects.ethanaldrich.net/vicehook/api/lua/vh.marker_add.html) displays a marker; verified business IDs and a native map-selection callback remain missing.
- Clocks: [native database](https://projects.ethanaldrich.net/vicehook/natives.html) lists in-game epoch seconds, and [game_time](https://projects.ethanaldrich.net/vicehook/api/lua/vh.game_time.html) describes pause-aware real gameplay milliseconds. The preview samples both at one-second intervals; clock jumps and reload baselines are deliberately conservative.
- Persistence: [store.set](https://projects.ethanaldrich.net/vicehook/api/lua/vh.store.set.html) writes JSON-able data in the mod's own store. This is not a native game save-slot transaction.
- BuckMe: Kerosene's [economy research](https://kerosene.gg/research/player/cash/) and [known limits](https://kerosene.gg/research/player/known-limits/) report that simple cash natives do not change the bank account, and their supported Set BuckMe operation only increases it. A safe transactional debit was not verified. Do not write a raw balance or claim a real payment.
- Alarm: reviewed public documentation does not establish a callable location-scoped alarm interception/deferral API. Global wanted/heat changes are not the requested mechanic and are intentionally excluded.

## Validation plan

1. Test the preview phone tile, fallback F9, alerts and text card on the user's actual ViceHook version and supported game build; collect P4sc4l entries in ViceHook.log if needed.
2. Confirm native contact modification and native map UI selection support, plus a verified in-game business catalog.
3. Identify supported in-game transactional debit and a location-specific fictional alarm callback that leaves standard responses untouched. Require end-to-end testing before accepting actual payment or enabling the effect.
4. Bind persistence to individual native save slots, test switching protagonists and restart behavior, and implement future custom mission unlock when available.

All research and integration concern fictional offline gameplay. No proprietary game files or downloaded game assets are included.

## v0.3 phone and map update

User verified v0.2 phone app/dialogue/payment preview under VODKA Continued / ViceHook 0.38.1; card was not visible, but inbox and simulated effect worked. Replaced full-screen alerts with a custom phone layer ([phone HUD API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html)). Input uses [documented keyboard and pad functions](https://projects.ethanaldrich.net/vicehook/wiki/lua-keys-and-frames.html). The game's waypoint reader is documented in the [Lua cookbook](https://projects.ethanaldrich.net/vicehook/wiki/cookbook.html). Native map is opened by the player; a verified automatic map-open binding is still missing. Card requests are deferred until free roam, with retry on failure, logging and an unread tile badge. Native in-game validation remains necessary.
