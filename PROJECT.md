# P4sc4l — project status

**Last updated:** 2027-01-02  
**Gameplay version:** v0.8.9 (separate multi-stack payment; frozen dispatch)  
**Target:** Windows offline GTA VI story mode, VODKA Continued / ViceHook 0.38.1.

## v0.8.9
- User confirmed v0.8.8 alarm/dispatch behavior but real debit was refused on the multi-stack checking balance.
- Separate payment ASI uses engine transaction plan, exact combined debit and readback. Persisted intent prevents automatic retry; preparation starts only after verified settlement. Actual in-game payment still requires verification.
- All alarm sources, core, dispatch settings and original v0.8.8 alarm ASI preserved; frozen manifest and CI enforce the payment-only migration.
- 24 Lua groups and portable payment-plan tests passed locally. See [payment test guide](docs/PAYMENT_089.md).

## 1. Approved design

- P4sc4l phone app; no company or location selection. Fictional central police dispatch disruption applies citywide to remote reports, not direct police sightings.
- Flat 10,000 BuckMe fee; real checking debit enabled by default from v0.8.8, actual in-game validation pending. No duplicate assignments, refund or cancellation after acceptance.
- Preparation: 60–120 real gameplay seconds. Ready message: "I hacked the comms network. it should take some time until they figure it out".
- Armed indefinitely until a qualifying dispatch attempt; then one shared random 90–240 gameplay-second window with visible MM:SS countdown. Further reports never extend it. Five-game-hour cooldown on expiry.
- Shared player state, immediate availability by default, optional future mission unlock. Existing paid preparing/armed previews migrate without another charge; previously active company windows enter cooldown.

## 2. Status / game test findings

- User log confirmed ASI loaded and detour installed, but no live interception; simulation timer and immediate stars/police observed. Preparation took seven real minutes. 7.5 ms startup Lua warning remained. Countdown appeared over loading screens.
- v0.8.1: removed manual preview trigger; v3 readiness and arm acknowledgements; new incident-level dispatch adapter with direct-sighting guard and restore attempt; no star-clearing workaround. The adapter can only request a change after an incident exists. Stars and units already dispatched are not removed. Universal emergency-call interception and actual game behavior remain unverified.
- Preparation now random 60–120 unpaused real seconds, effect 120–300 real seconds, cooldown 5 in-game hours. State-gated HUD and split/timed registration implemented. Actual overlay hiding and performance still need real-game verification.
- 11/11 Lua mock groups and portable C++ test passed. NativeDB signatures are inferred; use only a disposable free-roam save. Real debit disabled until actual service validation. Home tile deferred by agreement. The previous v0.8.0 and v0.7.0 releases remain available.

### v0.8.2
- User verified substantial police delay in v0.8.1; police arrived around 30–45 seconds before HUD expiry, audible bank alarm persisted. Log showed restoration at "not in gameplay" during inventory/clothing interaction.
- Transient menus, fades and map no longer restore dispatch; state changes are logged, and a direct sighting, incident change or confirmed end of the held window stops the countdown. Death/switch/mission terminate the active window; restoration waits for readable gameplay state.
- One shared alarm/incident token remains armed for the full paid window, even if the wanted incident starts first. v4 protocol requires matching Lua and ASI. Native logs report observed calls, held calls, argument count and actor mismatch; no speculative alarm muting or blanket police suppression.
- Startup observer, app registration, badge and title work split; title is built only when the phone opens, idle frames remain free of phone polling. Long synchronous ViceHook native initialization may still exceed 5 ms.
- 12/12 Lua mock groups and portable C++ gate test pass. Actual alarm suppression, dispatch timing and runtime performance pending user retest. No real debit or archive changes.

### v0.8.3

- Research comparison with [Bank Heist Mod by SIEMIPIER](https://github.com/SIEMIPIER/Bank-Heist-Mod) and ViceHook 0.38.1 NativeDB independently confirmed the same native handler and alternate read-only diagnostic routes. This is an independent implementation; no third-party mod code or assets are included.
- Native alarm filter accepts player-attributed calls or NPC-attributed calls at an exact fresh player robbery-site match. Calls without valid context pass through. Replay validates the original actor, owner and NPC site; already-active alarms are not replayed.
- Build- and native-ID-validated handler fast path, with existing alarm resolver fallback. The two optional observer hooks only count/read calls; they do not prevent state or ped-reaction changes.
- Read-only alarm-state probe logs TRUE/FALSE/unknown. This verifies the tested native state, not the actual audio. A separate engine path may still sound a siren. Incident validity, pre-star detection and civilian witness logging are added; no wanted suppression or incident deletion.
- One Lua countdown controls normal release, independent native heartbeat/ack loss still fails open. Phone initialization waits for valid gameplay; ASI yields longer when idle, batches logs, and samples sites only while armed/active.
- Experimental real BuckMe via documented ViceHook API is off by default. Strict read/debit/readback, no auto retry or cash fallback, persisted pending intent blocks uncertain duplicate payments; the engine's multi-stack limitation remains.
- 15 Lua mock groups and portable C++ gate test passed locally. In-game alarm suppression, pre-star incident validity, real payment and frame times require validation. No job network or ATM module added.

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

Suggested architecture, not approved: keep this in a separate optional gameplay module with its own JSON settings, state, timers, tests and native adapter. Do not mix it into the alarm assignment lifecycle or enable it by default. No ATM source code or implementation is included in v0.8.2.

## 4. Next steps

1. Test the new app and native robbery-alarm adapter on a disposable save. Capture evidence for the general dispatch / witness-call path before extending live integration.
2. Verify actual replay, countdown timing and direct police behavior. Do not hot-reload an active native window.
3. Validate real BuckMe debit only after service effect is verified; then resolve home-screen texture, native messaging and save-slot separation.
4. ATM concept remains separate and not approved for implementation.

See [installation](vicehook/README.md), [native details](vicehook/native/README.md), [research](docs/VICEHOOK_RESEARCH.md).

## v0.8.4 test release

See [ALARM_PHONE_RESEARCH_084.md](docs/ALARM_PHONE_RESEARCH_084.md) for the field-test findings, exact changes, sources and test procedure. New: strict raw native result decoding, alternate validated law-key lookups, complementary per-incident dispatch controls, pursuer detection, explicit alarm-only versus dispatch-hold HUD, v6 bridge, lazy phone observer and optional `phoneMode: "native-card"` (ViceMenu quote/accept, native text cards; no home app). Persistent native Contacts, WhatUp replies and Reminders are not implemented: the documented API can read but cannot insert them. No third-party mod dependency. No claim of verified police dispatch or actual native reminder insertion. Real BuckMe remains opt-in and off by default.

## v0.8.5 — alarm notices and phone replies

See [research and test guide](docs/PHONE_ALARM_085.md). v7 matching Lua/ASI required. Notifications distinguish actual intercepted versus passed-through player-related robbery report calls; known bank sites use the requested Bank wording. In the app, Text P4sc4l shows the 10k quote with both reply choices. Optional native-card mode opens the same reply choices from an incoming phone text without an app tile; request through ViceMenu. Persistent native Contacts and messaging are not supported by the verified runtime. Real payment remains opt-in, game behavior unverified.

## v0.8.6 — early dispatch restriction and evidence

[Research, implementation and test guide](docs/ALARM_DISPATCH_086.md). v8 protocol, replace Lua and ASI together. Experimental pre-incident local spawn restriction using an owned game handle; native dispatch-order evidence; read-only early report/dispatch/element probes; alternate alarm flag notification. A confirmed held robbery report is required for a visible countdown; a setter request or local spawn restriction alone is not proof of police delay. Default native-card mode avoids custom app initialization. Set phoneMode to app to retain the old tile. Native contact registration and universal engine interception remain unresolved. Offline disposable save only.

## v0.8.7 — phone-first, dispatch frozen

[Research, implementation and freeze policy](docs/PHONE_FREEZE_087.md). The default P4sc4l phone app is restored; ViceMenu is no longer needed. Deferred first-use discovery, limited focus polling, cached badges and reusable layers reduce UI work. The native engine and mechanics modules are locked to v0.8.6; release uses the original ASI (protocol v8). Runtime wiring and gameplay defaults are checked by the dispatch freeze CI gate. Actual in-game performance and complete dispatch interception remain unverified.


## v0.8.8 — conversation app and authorized timer/payment tuning

- Field test: v0.8.7 alarm and police delay successful; nearly five minutes felt too long. Home-screen custom title persisted over Settings and native messaging. User approved a distinct conversation-list/chat interface, 90–240 gameplay seconds and real BuckMe.
- No changes to alarm interception, incident polling, dispatch orders, restore/replay, direct-sighting handling, countdown gate or cooldown. The previous hard-coded 120-second lower validation bound changes to 90 in core and native gate/control only. Keep 300-second legacy ceiling to honor paid v0.8.7 assignments. Rebuild and replace ASI.
- Real 10,000 debit enabled by default with the unchanged verification adapter. Insufficient, refused and ambiguous payments reject the assignment; ambiguous debit locks further offers. ViceHook restrictions (including multiple checking stacks) can still prevent a purchase; no real-game payment claim.
- Conversation list, threaded incoming/outgoing bubbles, timestamp and unread badge, bounded persistent history in separate store, contact registry for future services. Home-screen title overlay removed, no full focus polling while app is unselected; no game archive changes. Native phone contacts still not inserted.
- Regression gate anchors against v0.8.7 and the v0.8.8 release lock; approved changes checked literally against prior core/native files. See [test guide](docs/PHONE_PAYMENT_088.md). No ATM feature implemented.
