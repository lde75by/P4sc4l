# P4sc4lAlarm — experimental native extension

This Windows x64 ASI is an experimental citywide robbery-alarm adapter, not a simulator. The user confirmed v0.8.7 gameplay; the rebuilt v0.8.8 binary awaits in-game confirmation. It targets the native alarm call observed in the user's ViceTrace.log on GTA VI build 1.0.2.1 / ViceHook 0.38.1. Normal alarm behavior remains the default if the plugin is absent, cannot attach, the location ID is zero, or the actor does not match the current player.

## Build and installation

1. Download the matching P4sc4l repository ZIP and replace the Lua files under `mods/scripts/p4sc4l` (preserve the assignment store).
2. Use the matching v0.8.8 `P4sc4lAlarm.asi` included in the release. The minimum accepted duration is now 90 seconds; the old ASI rejects values below 120. Alternatively build with Visual Studio C++ Build Tools and CMake in a Windows developer terminal:

   ```powershell
   cmake -S vicehook/native -B vicehook/native/build -A x64
   cmake --build vicehook/native/build --config Release
   ctest --test-dir vicehook/native/build -C Release --output-on-failure
   ```

3. With the game closed, place only `P4sc4lAlarm.asi` beside `ViceHook.dll`, not inside the Lua script folder. Confirm `nativeAlarmHook` is true in installed settings.json. Keep `showAlarmCountdown` true for the HUD. Use a disposable story-mode test save and back up your saves first.
4. Start the game, check ViceHook.log for `P4sc4lAlarm: experimental citywide robbery alarm detour installed; general dispatch unverified.` If the robbery hook is unsupported, the separate incident route may still be available; check the incident-native availability line. Do not trace the same native concurrently, and do not reload plugins or mods during an active live window.
5. Select **Disrupt police dispatch** and wait for confirmation. A supported player-attributed robbery alarm at any location should begin the countdown; the existing trace confirms only one native route. Check the log and observe whether normal alarm behavior resumes afterward.
6. The incident route may delay additional police dispatch after a new wanted incident is created. Direct officer sightings should restore/pass through. Existing officers and stars remain. Check for normal behavior and crashes in a disposable save. If something is wrong, quit and remove the ASI or disable `nativeAlarmHook` and `nativeDispatchIncident`. Real BuckMe checking payments are enabled by default via the separate Lua adapter; test with a disposable save.

## Design

- Resolves the handler by scanning the game image's function records for the native's embedded ID, restricted to the known PE timestamp. The resolver is adapted from [ViceHook v0.38.1](https://github.com/0x000NULL/vicehook/blob/v0.38.1/src/core.cpp), MIT; see LICENSE-ViceHook.txt. It refuses ambiguity, unsupported game versions and hook installation failures; the supported hookInstall API checks the live prologue.
- No hard-coded game memory address, no game archive modifications, and no global police or wanted-level changes.
- The detour accepts only the expected three scalar cells (location and two entity cells), a nonzero location ID, and either the sampled current player entity or an exact freshly sampled player-site match for an NPC actor. Other calls go directly to the original. It uses a fixed queue, deduplicates location hashes, and never sleeps or calls game functions on a native worker thread.
- The first queued alarm activates the Lua shared window through ViceHook's documented event bus. Subsequent supported locations are queued within the same window. Lua's pause-aware countdown sends release at expiry; an independent runtime watchdog expires abandoned controls and prevents a window from renewing. The plugin attempts replay through nativeCall on its script fiber, bypassing its own detour. The actual engine acceptance of a deferred call, correct actor signature and all other police-report routes need testing.
- If the protagonist changes or dies, a stale entity is not replayed; the window ends rather than guessing a new actor. Queue state is intentionally not persisted across process restarts. Full plugin hot reload during a native window may discard queued calls because unload is not a script fiber; **avoid it** until this has been validated. The Lua mod conservatively enters cooldown when loading an interrupted native window. This is not a production-ready alarm service.
- The legacy branch observation code is no longer used. The preview button has been removed; no live countdown without a native event or attempted incident setter.
- Only the robbery-alarm native is observed so far. A universal central dispatch hook and civilian emergency-call route are not established. This adapter does not claim to intercept those routes. The v6 event protocol prevents old binaries from arming new jobs.

## Tests

`alarm_gate_test.cpp` tests matching, multiple locations, deduplication, rejection of other actors and zero location IDs, no extension, expiry/release and no re-arm of a consumed token. Lua mock tests cover the event bridge and countdown, including no timer before activation. These are not game-engine tests. Windows builds are configured in GitHub Actions; portable gate tests can also run with a C++17 compiler.

## Incident-level adapter (original v0.8.3 design, see v0.8.4 notes below)

Lua `dispatch_incident.lua` uses three inferred game natives from the exact ViceHook NativeDB and documented typed `vh.native` API, after the ASI confirms they exist on build 1.0.2.1. It samples the current player's incident on the wanted event and at a throttled interval while armed/active, only after observing zero wanted, excludes direct sighting, and attempts restoration on expiry, direct sight, mission event or unload. No global police behavior or wanted level is modified. An already dispatched order is outside its control. The setter has no readback and original enabled state cannot be queried through the known API. A crash or game transition can prevent restoration; use a throwaway save. The direct-sight check and getter's law-faction argument are inferred and require in-game validation. The v6 bridge acknowledges arming and logs held/passed events; older binaries cannot activate it.

### v0.8.2 shared window

The incident route no longer disarms the robbery-alarm gate. Both paths use one token, heartbeat and Lua expiration. A late alarm event does not extend the countdown. A native release ends the shared active window; the incident adapter restores the matching incident when gameplay state is readable. Transient screen states suspend rather than cancel a hold. Native watchdog time excludes the known blocked gameplay states; timed-out tokens cannot be rearmed. Call-count and argument-count diagnostics distinguish a missed hook from an actor/ABI mismatch. An audible alarm may use an engine path other than the observed native; no unverified audio or global alarm setter is used. Retest required.

### v0.8.4 site matching and diagnostics

The known-handler fast path cross-checks the exact build timestamp, expected native ID block and live prologue before installation; on failure the original alarm scan is used. Known RVAs are independently documented in ViceHook's build-specific native database. The native site getter is sampled every 100 ms while armed/active, never on a worker thread. A 350 ms freshness limit and exact nonzero site match are required for an NPC actor; missing state falls through. At release, the original owner must still match and NPC actor existence and site must be confirmed. Already-active alarms are not replayed. Diagnostics poll the alarm-state getter and log state changes; optional site-state and ped-reaction detours count and pass through every call unchanged. The getter is not an audio monitor. Lua now validates the incident and can see an incident before stars if the engine exposes it; civilian witness state is read-only. The independent wall/gameplay deadline has been replaced by Lua's single shared release timer plus the existing native heartbeat/ack fail-open watchdog. This cannot guarantee later units were not already dispatched. No blanket wanted suppression, report cancellation, incident deletion or global clock changes.

Research reference: [Bank Heist Mod by SIEMIPIER](https://github.com/SIEMIPIER/Bank-Heist-Mod); independent implementation based on ViceHook's documented API and build-specific NativeDB. No code or assets from Bank Heist Mod are bundled. Do not simultaneously hook the same native through another mod. Windows compilation and offline tests do not establish engine behavior.

## v0.8.4 test release

See [ALARM_PHONE_RESEARCH_084.md](../../docs/ALARM_PHONE_RESEARCH_084.md) for the field-test findings, exact changes, sources and test procedure. New: strict raw native result decoding, alternate validated law-key lookups, complementary per-incident dispatch controls, pursuer detection, explicit alarm-only versus dispatch-hold HUD, v6 bridge, lazy phone observer and optional `phoneMode: "native-card"` (ViceMenu quote/accept, native text cards; no home app). Persistent native Contacts, WhatUp replies and Reminders are not implemented: the documented API can read but cannot insert them. No third-party mod dependency. No claim of verified police dispatch or actual native reminder insertion. Real BuckMe remains opt-in and off by default.

## v0.8.5 — alarm notices and phone replies

See [research and test guide](../../docs/PHONE_ALARM_085.md). v7 matching Lua/ASI required. Notifications distinguish actual intercepted versus passed-through player-related robbery report calls; known bank sites use the requested Bank wording. In the app, Text P4sc4l shows the 10k quote with both reply choices. Optional native-card mode opens the same reply choices from an incoming phone text without an app tile; request through ViceMenu. Persistent native Contacts and messaging are not supported by the verified runtime. Real payment remains opt-in, game behavior unverified.

## v0.8.6 — early dispatch restriction and evidence

[Research, implementation and test guide](../../docs/ALARM_DISPATCH_086.md). v8 protocol, replace Lua and ASI together. Experimental pre-incident local spawn restriction using an owned game handle; native dispatch-order evidence; read-only early report/dispatch/element probes; alternate alarm flag notification. A confirmed held robbery report is required for a visible countdown; a setter request or local spawn restriction alone is not proof of police delay. Default native-card mode avoids custom app initialization. Set phoneMode to app to retain the old tile. Native contact registration and universal engine interception remain unresolved. Offline disposable save only.

## v0.8.7 — phone-first, dispatch frozen

[Research, implementation and freeze policy](../../docs/PHONE_FREEZE_087.md). The default P4sc4l phone app is restored; ViceMenu is no longer needed. Deferred first-use discovery, limited focus polling, cached badges and reusable layers reduce UI work. The native engine and mechanics modules are locked to v0.8.6; release uses the original ASI (protocol v8). Runtime wiring and gameplay defaults are checked by the dispatch freeze CI gate. Actual in-game performance and complete dispatch interception remain unverified.


## v0.8.8 — approved timer-only rebuild

The v0.8.7 alarm and dispatch behavior remains frozen. Only the numeric lower bound (120 to 90 seconds) differs in alarm_hook.cpp and alarm_gate.hpp. New assignments are restricted by shipped configuration to 90–240 seconds; the native ceiling of 300 seconds remains only for compatibility with legacy paid assignments. Protocol v8 unchanged. The native test checks the new lower bound, upper rejection and legacy compatibility. The binary must be replaced because the old ASI would reject 90–119 seconds.
