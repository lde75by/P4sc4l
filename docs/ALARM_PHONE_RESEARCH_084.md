# v0.8.4 — incident dispatch and native phone interactions

Target: offline story-mode game 1.0.2.1 / ViceHook 0.38.1.

## v0.8.3 field test

The tester heard no bank siren. The wanted event was logged 5 seconds before the robbery detour, two NPC-origin calls were held, and the site's internal alarm flag later became active. The incident adapter never logged a valid incident or a dispatch-disable request. A timer from a held robbery alarm is not proof of police dispatch delay. The ped-reaction observer was refused by the hook engine; we do not force the hook or guess a replacement.

## Changes

- Decode raw signed 32-bit results and raw boolean cells from unnamed native IDs, and log lookup/sighting failures. Validate incident ownership via the player's getter. Try current-law key first, then the documented script law key 298468673 and law-type candidate 1, read-only until validation. Probe alternate keys at most once per second before stars; post-wanted event sampling is immediate. The alternate keys are candidates, not proven on this player's game.
- In addition to the prior incident dispatch-enable native, the build-specific dispatch-cops toggle is tried only on the newly validated player incident. Restore both on release if the same incident remains valid. The second toggle and pursuer query are configurable. Do not clear wanted levels, remove existing police or modify mission/other incidents. No guarantee that already queued orders are cancelled; no getter for the original dispatch flags is established. Use a disposable save.
- Read the player's law pursuer count during active/armed phases. If a positive count or direct sighting is observed, end the incident dispatch hold; a separate alarm-only hold is labeled as such. `DISPATCH HOLD` means a setter was requested, not proof of absence of police. A site alarm flag during the robbery hold is logged separately; no speculative alternate alarm-state writes.
- v6 event protocol rejects mismatched Lua/ASI versions. Keep the existing gameplay seconds countdown and watchdog. Native code does not execute extra heap scans for phone integration.
- Default app mode separates lightweight phone screen tracking from full home observer initialization, deferring the latter until the phone is seen. This may need a second phone opening on the first run. The tracking/registration calls may still have a one-time cost. Native-card mode skips the home tile, title layer and observer entirely. Commission via ViceMenu > Lua mods > P4sc4l; choose Request dispatch quote then Accept quote. Native text cards are queued for free roam, not during menus. Read status requeues a native status card. Read acknowledgement via `phone_card` where emitted; a card ID alone does not guarantee delivery. Both modes use a 30-second native ready card. No real debit by default.
- The optional explicit phone capability probe reads Contacts, WhatUp threads and Reminders once after the phone is opened. Counts and elapsed time only, no personal in-game contents. Not a new contact/reminder/message writer. Do not run during a timed job.

## Source evidence

- [ViceHook v0.38.1 NativeDB](https://github.com/0x000NULL/vicehook/blob/v0.38.1/data/natives-1794606036.json), [inferred names](https://github.com/0x000NULL/vicehook/blob/v0.38.1/data/native-names.json), [Lua native ABI](https://projects.ethanaldrich.net/vicehook/wiki/lua-natives.html).
- [VISE reverse-engineering Law reference](https://letilav0.github.io/VISE/): incident ID required for `SET_DISPATCH_COPS_FOR_PLAYER`, player-ped law-pursuer count. Note these are reverse-engineered descriptions, not official game API or live verification of this mod.
- [ViceHook phone API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html) and [events](https://projects.ethanaldrich.net/vicehook/wiki/lua-timers-and-events.html): cards are displayed but not added to the message store, contacts and reminders are read-only.
- [Kerosene phone research](https://kerosene.gg/research/handbook/phone/): custom reminders/list entries demonstrated with temporary game UI objects; conversation page prototype borrows an existing native page, relies on moving heap object management, does not add actual persistent records. Independent native contact registration, real replies and calls are not established. No implementation copied or dependency introduced. This release intentionally does not write into those undocumented UI structures.

## Test checklist

1. Replace both files with game closed; retain default app or set `phoneMode` to `native-card` to compare performance.
2. Commission and wait for native ready notification. Open phone while card visible; observe if log reports native text card opened.
3. Test a new robbery with no existing wanted level. Report whether audible siren plays, when stars appear, when police first arrive, countdown label and remaining seconds. Send ViceHook.log. Expected diagnostics include raw law lookup results, validated incident ID/key, both dispatch request controls, law pursuer count, and any internal alarm flag bypass.
4. Test no app mode separately if desired; record whether the 10.5 ms warning repeats. No app logo or contact registration in this mode.

Local automated tests cover control flow only. In-game incident lookup, native setter effects, phone-card delivery, performance and alternate alarm path still require validation.
