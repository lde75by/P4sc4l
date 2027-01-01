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
- BuckMe: Kerosene's [economy research](https://kerosene.gg/research/player/cash/) and [known limits](https://kerosene.gg/research/player/known-limits/) report that simple cash natives do not change the bank account, and their supported Set BuckMe operation only increases it. A safe transactional debit was not verified in our mod. The new ViceHook 0.38 debit capability identified below supersedes the earlier lack of a supported debit. Do not write a raw balance or claim a real payment.
- Alarm: reviewed public documentation does not establish a callable location-scoped alarm interception/deferral API. Global wanted/heat changes are not the requested mechanic and are intentionally excluded.

## Validation plan

1. Test the preview phone tile, fallback F9, alerts and text card on the user's actual ViceHook version and supported game build; collect P4sc4l entries in ViceHook.log if needed.
2. Confirm native contact modification and native map UI selection support, plus a verified in-game business catalog.
3. Identify supported in-game transactional debit and a location-specific fictional alarm callback that leaves standard responses untouched. Require end-to-end testing before accepting actual payment or enabling the effect.
4. Bind persistence to individual native save slots, test switching protagonists and restart behavior, and implement future custom mission unlock when available.

All research and integration concern fictional offline gameplay. No proprietary game files or downloaded game assets are included.

## v0.3 phone and map update

User verified v0.2 phone app/dialogue/payment preview under VODKA Continued / ViceHook 0.38.1; card was not visible, but inbox and simulated effect worked. Replaced full-screen alerts with a custom phone layer ([phone HUD API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html)). Input uses [documented keyboard and pad functions](https://projects.ethanaldrich.net/vicehook/wiki/lua-keys-and-frames.html). The game's waypoint reader is documented in the [Lua cookbook](https://projects.ethanaldrich.net/vicehook/wiki/cookbook.html). Native map is opened by the player; a verified automatic map-open binding is still missing. Card requests are deferred until free roam, with retry on failure, logging and an unread tile badge. Native in-game validation remains necessary.


## v0.4 logo and BuckMe update

- Generated original artwork is included at `vicehook/scripts/p4sc4l/logo.png`. The app uses the documented Lua drawing APIs on its own phone layer. The separately installable native icon uses a private numeric UI picture key; vicerpf's texture-store addition code accepts an absent key and uses a compatible donor of the same dimensions. This is an additive change only if the local check confirms the key does not exist. See [drawing](https://projects.ethanaldrich.net/vicehook/wiki/lua-drawing.html), [phone tiles](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html), and [vicerpf texture-store implementation](https://github.com/0x000NULL/vicerpf/blob/main/src/ttpf.rs). Native archive build and visual output have not been tested here.
- [ViceHook 0.38 release notes](https://projects.ethanaldrich.net/vicehook/README.html) now document BuckMe checking debits through negative moneyAdd, with Lua money/money_add bindings. The author's C++ test was on a copied save in larp; mission and multi-stack debits are refused and at least $1 remains. Lua and VODKA debit validation is still required. Do not assume cash or total bank balance equals spendable checking. Keep the existing simulated payment, and do not charge real game funds until payment and actual service are tested. Next: read checking, verify exact debit on a disposable save out of missions, reject insufficient/multi-stack cases, verify subsequent purchases and reload; add an idempotent payment state before enabling production use.


## v0.5 target lookup and timing

- Map-first classification uses a small provisional catalogue of community-published game coordinates (GTA6Help / GTAVIMap by jeanropke: https://gta6help.com/map/banks/ , https://gta6help.com/map/payday-loans/ , https://gta6help.com/map/jewelry-stores/). This metadata is not a game asset or a native business ID. Do not treat it as verified native coordinate alignment. No real-world equivalents are used. The lookup rejects unmatched and ambiguous waypoints.
- ViceHook v0.38.1's Lua binding source (https://github.com/0x000NULL/vicehook/blob/v0.38.1/menu/luahost.cpp) confirms `vh.money("checking")` reads the checking balance in dollars and returns nil when unavailable; negative `vh.money_add("checking", amount)` can debit but may be refused. We use only the read function pending live validation of payment and alarm service.
- The previous Lua accept logic copied inbox, unread and pending-card state from the previous job. v0.5 clears it and requires at least 60 elapsed gameplay seconds as well as the existing 30–60 game minutes, resetting the sample baseline on acceptance. This prevents a game-clock jump or stale message from presenting an immediate completion.
- The archive installer records its successful install outside the shipped settings file to preserve icon selection on updates. Native tile rendering still depends on the local archive loader; no game-side confirmation is available.


## v0.6 company-wide assignment and native alarm investigation

The user captured a real alarm in ViceTrace.log on ViceHook 0.38.1. The native `VI_TRIGGER_ROBBERY_LOCATION_ALARM` (0x458EBEB961382E0A) was called, and `VI_IS_ROBBERY_LOCATION_ALARM_ACTIVE` (0xBB37C9E0E033A2A5) transitioned from false to true. The low 32-bit identifier was `77F7D5B4`; the two query threads passed different high words, 1 and 2, consistent with a uint parameter whose upper bits should not be used for branch identification. The user identified the business as Lombank, exact branch unknown. No `VI_START_ROBBERY_AT_LOCATION` call was captured. This confirms the alarm path on that test, not all robbery scripts or police-report paths.

- Native database: [ViceHook natives](https://projects.ethanaldrich.net/vicehook/natives.html). The source describes the alarm native's location hash and ped arguments; the user's trace is direct evidence of execution, not evidence that a plugin can safely suppress it.
- Caller observation: [nativeWatch and SDK](https://projects.ethanaldrich.net/vicehook/README.html). The callback runs after the original call and must return immediately; it cannot provide the requested delay.
- C++ hooking: [hookInstall and patternFind](https://projects.ethanaldrich.net/vicehook/wiki/already-built-in.html). A unique handler location, calling convention, argument lifetimes, and pre-execution behavior still need verification on the supported build. No guessed address, raw memory write, global wanted-level change or executable hook is shipped.

The phone now selects companies. The core normalizes observed location hashes and rejects duplicates and unknown ownership, preserves previous paid preview jobs, and returns a single shared time budget to all matching branches. The new Lua read-only probe checks the mapped hash while an assignment is armed; it does not mark the job used because the actual alarm has already happened. Native queries are limited to one per second, and only for the selected company. The entire company catalogue is provisional; only one Lombank hash is backed by the trace. There is deliberately no wildcard fallback.

Next integration milestone: validate the read-only probe in the player's game; collect additional hashes from gameplay under each chosen company; establish a supported pre-call interception and safe deferred dispatch on the game script thread. Validate that neither unrelated companies nor existing alarms are changed, that multiple branch calls share one expiry, that pending native calls are safely handled on quit/reload, and that failures leave standard alarms intact. Only enable native debit after that end-to-end effect is verified. The current prototype's C# simulator remains historical; the active Lua implementation is the source of current gameplay rules.


## v0.7 HUD countdown and experimental pre-execution native bridge

The countdown appears only for an active window and is recorded into a cached ViceHook draw layer when the displayed second changes. It uses the same pause-aware Lua remaining time and differentiates preview from native interception. No countdown begins merely because the read-only alarm observer sees an active alarm.

The first experimental native adapter is in `vicehook/native`. It targets the observed alarm native via its embedded ID on the supported PE timestamp, using an adapted MIT-licensed ViceHook handler scan and documented hookInstall API. No proprietary game code or assets are shipped. The bounded gate queues the scalar original arguments for mapped branches when the actor equals the sampled player, emits a start event to the Lua mod and attempts replay on the script fiber at expiry. It refuses unsupported builds and unknown hashes. This is source-level live interception implementation, not confirmation of successful game execution. The C++ gate and Lua bridge have offline tests; Windows build and in-game validation, notably actor matching, replay, and full plugin reload safety, remain pending. Only one Lombank branch hash is known. See [native ASI instructions](../vicehook/native/README.md).

