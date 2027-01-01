# P4sc4l — project status

**Last updated:** 2027-01-01  
**Gameplay version:** v0.8.0 (central dispatch preview and experimental robbery alarm ASI)  
**Target:** Windows offline GTA VI story mode, VODKA Continued / ViceHook 0.38.1.

## 1. Approved design

- P4sc4l phone app; no company or location selection. Fictional central police dispatch disruption applies citywide to remote reports, not direct police sightings.
- Flat 10,000 BuckMe fee; payment is simulated until actual debit/service validation. No duplicate assignments, refund or cancellation after acceptance.
- Preparation: 30–60 in-game minutes and at least 60 gameplay seconds. Ready message: "I hacked the comms network. it should take some time until they figure it out".
- Armed indefinitely until a qualifying dispatch attempt; then one shared random 120–300 gameplay-second window with visible MM:SS countdown. Further reports never extend it. Five-game-hour cooldown on expiry.
- Shared player state, immediate availability by default, optional future mission unlock. Existing paid preparing/armed previews migrate without another charge; previously active company windows enter cooldown.

## 2. Status

| Component | Status |
|---|---|
| Phone app/header logo | Confirmed in earlier user tests |
| Home tile texture | Separate ViceRPF package; unverified |
| Citywide gameplay UI/lifecycle | Implemented and offline tested |
| Universal emergency dispatch interception | Pending: native entry point not identified |
| Robbery alarm interception | Experimental ASI using observed game native, no company filter; unverified in-game |
| Direct police sighting | Not intercepted by mod policy; in-game behavior unverified |
| BuckMe | Read-only checking API and simulated fee; real debit disabled |
| Native card | Requested via phone API; real display unverified |
| HUD and persistence | Implemented and offline tested; native save-slot separation pending |
| Prior version | v0.7.0 preserves company-specific design and countdown |

The original trace identified a robbery alarm native and one Lombank location. It did not establish the central dispatch or witness emergency-call pathway. The new ASI handles only the observed robbery-alarm interface, with player attribution and the same bounded queue, watchdog and replay checks. No global police/wanted-level workaround is used. The distinct v2 event protocol prevents accidental activation by older ASIs. Universal dispatch, actual deferral and replay remain pending in-game validation. See [native README](vicehook/native/README.md).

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

Suggested architecture, not approved: keep this in a separate optional gameplay module with its own JSON settings, state, timers, tests and native adapter. Do not mix it into the alarm assignment lifecycle or enable it by default. No ATM source code or implementation is included in v0.8.0.

## 4. Next steps

1. Test the new app and native robbery-alarm adapter on a disposable save. Capture evidence for the general dispatch / witness-call path before extending live integration.
2. Verify actual replay, countdown timing and direct police behavior. Do not hot-reload an active native window.
3. Validate real BuckMe debit only after service effect is verified; then resolve home-screen texture, native messaging and save-slot separation.
4. ATM concept remains separate and not approved for implementation.

See [installation](vicehook/README.md), [native details](vicehook/native/README.md), [research](docs/VICEHOOK_RESEARCH.md).
