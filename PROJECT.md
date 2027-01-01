# P4sc4l — project status

**Last updated:** 2027-01-01  
**Current gameplay version:** v0.7.0 (Lua and experimental native ASI)  
**Target:** Windows, offline GTA VI story mode; user's runtime: VODKA Continued with ViceHook 0.38.1.  
**Gameplay source:** `main` branch / v0.7.0 manifest

This document is the project handover and decision record. It distinguishes approved design, implemented preview logic, verified in-game behavior, and pending work. The original C# prototype is retained for historical reference; the active implementation is the ViceHook Lua mod.

## 1. Approved gameplay design

### P4sc4l company assignment

- P4sc4l is accessible from the in-game phone. A native contact/call or message thread remains a longer-term goal; the current implementation is a custom phone app.
- The player selects a banking company or payday loan chain, not an individual branch or waypoint. The narrative is a compromise of the fictional company's central communications system, followed by its repair after discovery.
- Eligible companies: Lombank, Fleeca, ShoreFront, Gibson Brothers Bank, Druthers State Bank; Quick Buck, Payday Loans Store, Cash Flow. This is a provisional in-game company catalogue, not a fully validated native branch catalogue.
- Flat price: 10,000 fictional BuckMe. No risk-based pricing or jewelry targets.
- Other businesses are refused: "seriously ? don´t waste your time. I sure won´t waste mine. thats not worth the hassle".
- One assignment at a time; no payment on refusal or decline; no cancellation or refund after acceptance.
- Preparation: random 30–60 in-game minutes, plus at least 60 seconds of unpaused gameplay. Upon completion, the message is: "I hacked the comms network. it should take some time until they figure it out".
- A ready assignment remains armed indefinitely until the first matching robbery/alarm that can actually be deferred.
- First matching robbery activates one random 120–300 gameplay-second window. All branches of that company share the window; another branch does not reset or extend it. Other companies remain unaffected.
- A visible MM:SS countdown begins at the first matching alarm attempt (not during preparation or while armed); it disappears at expiry.
- Normal alarm behavior resumes at expiry, followed by at least five in-game hours of cooldown. The player cannot buy another assignment while one is preparing, armed, active, or in cooldown.
- The hacker does not refund payment if the player doesn't benefit from the service.
- Shared assignment for Lucia and Jason; immediate availability by default, with a future custom mission unlock retained as an extension point.

## 2. Current implementation and verification

| Component | Status |
|---|---|
| Phone app registered and drawn on native phone screen | Confirmed in-game in earlier versions |
| Original P4 artwork in app/title strip | Confirmed in-game in earlier versions |
| P4 artwork in actual home-screen tile | Not confirmed; user still saw the stock placeholder |
| Company/category selection and refusal | Implemented in Lua v0.6.0; offline tested, in-game validation pending |
| Flat fee and payment acceptance | Implemented with a simulated ledger; real BuckMe debit disabled |
| Read-only live BuckMe balance | Implemented via documented ViceHook API; in-game verification pending |
| Preparation clocks, ready message, custom inbox, badge | Implemented; separate inbox works in earlier user tests; native text card display not yet confirmed |
| Company-wide window, branch eligibility, cooldown | Implemented as preview/core rules; offline tested |
| Native alarm activation | Confirmed by user's ViceTrace.log for one Lombank branch |
| Native read-only alarm observer | Implemented in v0.6.0; actual Lua query needs in-game validation |
| Actual alarm deferral | Experimental Windows ASI source implemented; build and live game validation pending; no global police/wanted-level workaround |
| HUD countdown | Implemented as cached layer for preview or intercepted native window, tested offline |
| Persistence | Mod-local store; legacy paid previews migrated; native game save-slot isolation pending |
| Performance | Idle-frame calls reduced and retries throttled in v0.5.1; offline regression tests pass, actual frame cost needs rechecking |
| Tests | 18/18 Lua offline test groups and portable C++ gate test passed for v0.7.0; no full in-game end-to-end verification |

### Native alarm evidence and blockers

The user captured `VI_TRIGGER_ROBBERY_LOCATION_ALARM` (0x458EBEB961382E0A) and `VI_IS_ROBBERY_LOCATION_ALARM_ACTIVE` (0xBB37C9E0E033A2A5) switching from false to true. Low 32-bit location hash: `77F7D5B4`. The user identified the company as Lombank but does not remember the exact branch. `VI_START_ROBBERY_AT_LOCATION` was not observed in that trace.

The new probe reads the mapped alarm while the selected company's job is armed. It makes no native alarm change and does not start the effect based on a late observation. The documented native watcher runs after a call. A separate experimental ASI now resolves and detours the target before execution, queues matching original arguments and attempts replay on expiry. Native handler attachment, exact actor match, replay and complete branch ownership still need in-game verification. Unknown native locations fail closed. No true debit is enabled before the paid service can be delivered.

For the home icon, use the separate ViceRPF texture installer and mod loader; copying Lua files alone does not install the texture. A successful archive install and actual displayed icon have not been verified by the user. Collect installer output and the P4sc4l registration line in ViceHook.log if needed.

See [native ASI documentation](vicehook/native/README.md) for build, installation and live-test restrictions. Do not hot-reload an active native window.

## 3. Proposed expansion: fictional ATM skimmer gameplay

**Status: concept only, not approved for implementation yet.** The player asked for feasibility only and explicitly instructed not to build it yet. This is an offline game mechanic; all interactions, payouts, and detection are fictional game state, not actual financial-card information or devices.

### User-proposed gameplay

- When the player approaches/interacts with an in-game ATM, retain the regular Y interaction and offer an additional A or B controller action: "Install card skimmer".
- Installation takes time rather than completing instantly.
- Once installed, indicate the active ATM on the game map with a distinct marker or red icon.
- For each installed ATM, generate random fictional BuckMe income between 50 and 250 every five in-game minutes.
- On each generated transaction, apply a chance of discovery and removal. Discovery probability rises with the duration of operation.
- On discovery, stop future payouts and remove the active map indicator.

### Feasibility and open decisions

| Item | Feasibility / open question |
|---|---|
| ATM selection | Need a reliable native ATM entity or interaction identifier; not established |
| Existing interaction menu | Native insertion unverified; separate contextual HUD prompt is a possible fallback |
| Controller action | ViceHook input/HUD prompts are documented; avoid conflicts with stock controls |
| Installation UI | Timer/progress UI feasible; suitable in-game animation and interruption rules unconfirmed |
| Map indicator | Native mod-owned markers, colors and sprites documented; per-ATM stock-icon replacement unverified |
| BuckMe payout | ViceHook 0.38+ documents checking-account credit; verify Lua behavior and persistence before enabling it |
| Income/detection | Independent simulated in-game transactions and timed detection state are feasible; no actual NPC transaction data required |
| Persistence | Mod-local state feasible; save-slot binding and offline progression rules not agreed |
| Balance tuning | Installation time, item acquisition/cost, concurrent limit and probability curve remain unconfirmed |

Suggested architecture, not approved: keep this in a separate optional gameplay module with its own JSON settings, state, timers, tests and native adapter. Do not mix it into the alarm assignment lifecycle or enable it by default. No ATM source code or implementation is included in v0.7.0.

## 4. Priorities and next steps

1. Validate company-selection UI and current alarm-status probe on the user's actual runtime; collect additional native branch hashes only as needed through in-game testing.
2. Build the first native ASI, then validate the pre-execution hook, branch ownership, shared window expiry and ordinary alarms for other companies on a disposable story-mode save. Full plugin reload is not safe during an active native window.
3. Validate real BuckMe debit and transaction persistence on a disposable/story-mode test save only after the actual purchased effect is working.
4. Resolve native home-screen P4 icon installation and confirm the native message card; recheck performance in ViceMenu.
5. Establish native save-slot separation and lifecycle behavior for reloads, protagonist changes, and later custom mission unlock.
6. Revisit ATM concept only when the user explicitly authorizes implementation and agrees outstanding gameplay decisions.

## 5. References

- [Current installation and gameplay](vicehook/README.md)
- [ViceHook research and trace evidence](docs/VICEHOOK_RESEARCH.md)
- [Original simulator architecture and integration contract](docs/INTEGRATION.md)
- [Active Lua configuration](vicehook/scripts/p4sc4l/settings.json)
- [Active Lua tests](vicehook/tests/run.lua)
- [ViceHook HUD and phone APIs](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html)
- [ViceHook game, money and marker APIs](https://projects.ethanaldrich.net/vicehook/wiki/lua-game.html)
- [ViceHook call tracer](https://projects.ethanaldrich.net/vicehook/wiki/call-tracer.html)
