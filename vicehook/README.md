# P4sc4l v0.8.8 — Experimental central police dispatch

Offline GTA VI story mode, ViceHook 0.38.1 / VODKA Continued, build 1.0.2.1. Tested v0.8.0 loaded the ASI and installed its detour but did not activate a live window; screenshots showed the simulation. v0.8.1 successfully delayed police in a user test, but restored dispatch early during inventory use and did not stop the audible bank alarm. v0.8.2 addressed both code paths. v0.8.3 held two NPC-origin alarm calls and the audible siren was absent, but police arrived early. v0.8.4 adds raw result decoding, alternate incident lookup, dual dispatch controls and native-card mode; in-game verification is pending.

## v0.8.5 — alarm notices and phone replies

See [research and test guide](../docs/PHONE_ALARM_085.md). v7 matching Lua/ASI required. Notifications distinguish actual intercepted versus passed-through player-related robbery report calls; known bank sites use the requested Bank wording. In the app, Text P4sc4l shows the 10k quote with both reply choices. Optional native-card mode opens the same reply choices from an incoming phone text without an app tile; request through ViceMenu. Persistent native Contacts and messaging are not supported by the verified runtime. Real payment remains opt-in, game behavior unverified.

## v0.8.6 — early dispatch restriction and evidence

[Research, implementation and test guide](../docs/ALARM_DISPATCH_086.md). v8 protocol, replace Lua and ASI together. Experimental pre-incident local spawn restriction using an owned game handle; native dispatch-order evidence; read-only early report/dispatch/element probes; alternate alarm flag notification. A confirmed held robbery report is required for a visible countdown; a setter request or local spawn restriction alone is not proof of police delay. Default native-card mode avoids custom app initialization. Set phoneMode to app to retain the old tile. Native contact registration and universal engine interception remain unresolved. Offline disposable save only.

## v0.8.7 — phone-first, dispatch frozen

[Research, implementation and freeze policy](../docs/PHONE_FREEZE_087.md). The default P4sc4l phone app is restored; ViceMenu is no longer needed. Deferred first-use discovery, limited focus polling, cached badges and reusable layers reduce UI work. The native engine and mechanics modules are locked to v0.8.6; release uses the original ASI (protocol v8). Runtime wiring and gameplay defaults are checked by the dispatch freeze CI gate. Actual in-game performance and complete dispatch interception remain unverified.

## v0.8.8 — conversations and payment

[Changelog and test guide](../docs/PHONE_PAYMENT_088.md). The user confirmed v0.8.7 behavior. Keep the tested mechanics; change only the timer validation minimum and new assignment range (90–240 seconds). Enable actual BuckMe checking debit by default, using the existing experimental verification adapter. Conversation list and persistent chat history replace the old status screen, and the custom home-screen title is removed. Replace **both** ASI and Lua files (the old ASI rejects durations below 120 seconds).

## Install / test on Windows

1. Close the game completely. Back up your game saves and existing mod directory. Use a disposable save in free roam, not a mission. Do not reload during an active window.
2. Extract the matching release ZIP. Copy `scripts/p4sc4l` into the launcher's `mods/scripts/p4sc4l` folder, replacing the source, config and manifest. Replace `P4sc4lAlarm.asi` beside `ViceHook.dll`. v0.8.8 requires the included rebuilt ASI for 90–119-second durations (protocol v8). Preserve the store if desired; to reset testing, rename `store.json` with the game closed.
3. Launch the game. Check `ViceHook.log` for plugin loaded, v8 subscriptions ready and incident dispatch natives present. Default app mode: open the in-game phone and select P4sc4l. Open the P4sc4l conversation, choose Request assignment, then accept or decline. Verify the actual BuckMe checking balance decreases by exactly 10,000 on acceptance. The first opening may initialize tracking; reopen once if needed. ViceMenu is optional in native-card mode only. Wait 60–120 unpaused real gameplay seconds; the phone shows MM:SS. Ready message is requested as a native card outside the phone.
4. Allow the mod to arm during free roam with no pre-existing wanted incident. The log should show Lua token arming and native acknowledgement. No test button remains. In an ordinary in-game test incident, observe the HUD, whether new police units arrive and the behavior after expiry. `DISPATCH HOLD` means the per-incident setters were requested; `ALARM HOLD ONLY` means the robbery-hook event arrived without a verified incident hold. `POLICE ACTIVE | ALARM HOLD` indicates the game reported pursuers or a direct sighting. Neither label verifies the actual game outcome.
5. The incident route may show wanted stars immediately because it acts on an already-created incident, and it cannot recall units already dispatched. Officers who see the player should cause restoration/pass-through. The mod does not clear stars or make police ignore the player. A first dispatch order may precede the event/poll; this is not yet a universal emergency-call hook.
6. The HUD is rendered only when the sampled game state reports free play. Timers use real elapsed time, excluding observed menu/loading/cutscene/pause intervals. The game may freeze Lua callbacks when paused; actual overlay visibility needs retesting. Cooldown remains five in-game hours.
7. On expiry the adapter attempts to restore dispatch for the same current incident; see log. If anything is wrong, exit the game, disable both `nativeAlarmHook` and `nativeDispatchIncident` or remove the ASI, and reload the disposable save. Do not use this experimental release on your main save.

## Gameplay and diagnostics

- Before testing, check `P4sc4lAlarm: build-verified known alarm handler` (or detour installed via fallback), `read-only observer site-state` and `ped-reaction`, and v8 readiness. Use only this matching ASI; do not install Bank Heist Mod or a tracer on the same handler.
- A matching NPC-initiated alarm can now be deferred when the player is at the same native robbery site. Look for `site-matched=`, `site ... alarm active=true/false/unknown`, `observer state calls=`, `civilian witnesses active=` and `wanted=... incident=...`. The alarm state getter does not prove that the local siren sound matches the state's boolean.
- Native dispatch controls are applied only to a validated new player incident, potentially before wanted stars appear. The existing timer runs on Lua's gameplay clock; the native bridge keeps heartbeat/ack fail-open safeguards instead of a competing countdown. A first dispatch order may still precede detection.

- Retest a bank incident with the same inventory/clothing interaction. A transient UI should pause/hide the timer without restoring dispatch. If the incident ends or direct sighting forces restoration, the timer should disappear and cooldown begin. Existing officers and earlier dispatch orders are unaffected.
- Check whether the audible bank alarm stays silent until release. The v0.8.1 bridge disarmed the robbery gate when the incident route started first; v0.8.2 retains the same token until the shared window ends. This fixes a known integration defect, not proof that every audible alarm uses that native. Look for `alarm calls observed=… held=… last argc=…`, `state suspended`, `state resumed`, and `dispatch window ended` in the log.
- Startup work is split; check whether ViceHook still reports a >5 ms Lua frame, and include the separate `P4sc4l perf:` lines. Native synchronous initialization may still spike.

- One assignment, random shared 90–240 seconds for new assignments (previously paid windows keep their saved duration), no repeat extension, no refunds. Old active preview windows enter cooldown on restart; already-paid preparation migrates to the new timer. Actual BuckMe is enabled by default; no simulated fallback after a failed debit.
- Log lines begin `P4sc4l bridge:`, `P4sc4l dispatch:`, `P4sc4lAlarm:` and `P4sc4l perf:`. Send the complete latest ViceHook.log, plus whether stars appeared, whether new responding units appeared during the timer, and whether dispatch resumed after it.
- The per-incident native signatures are inferred and not game-tested in the [ViceHook v0.38.1 NativeDB](https://github.com/0x000NULL/vicehook/blob/v0.38.1/data/native-names.json). We do not know whether the game already disabled dispatch for an incident; the adapter limits changes to newly observed player incidents in free roam and avoids missions observed by the event bus. It restores only a still-current matching incident. Mission detection on load and restoration after a crash cannot be guaranteed.
- Home-screen icon is optional and deferred. No ViceRPF needed for gameplay.

## Logo on the phone home screen (optional native texture)

The normal Lua update includes `logo.png` and displays it in the app header and conversation list. No archive mod is required. The old custom title strip is removed. For the actual home tile, ViceHook expects a game UI picture key rather than a PNG file. The optional [home-icon package](home-icon/) adds the original 128 × 128 logo under a private key, `66d55e93e992f9eb`, without intentionally replacing any stock icon.

**Easy installation:** with the game closed and the Lua update copied, double-click `vicehook/Install-HomeIcon.cmd` from the extracted repository. Enter your game, launcher mods and ViceRPF executable paths when prompted. The script runs the local archive check, requires confirmation, installs the texture verifies the rebuilt UI store exists, enables `nativeHomeIcon` in the installed settings, and creates a small `home-icon.installed` marker only after successful installation. Keep that marker across updates: the default `"auto"` setting reads it. Explicit false disables the icon. It backs up settings and does not touch the assignment store. The installer has not been run on Windows here.

If ViceRPF or its mod loader is missing, install the compatible tools from the official sources. The native tile cannot be changed by copying the Lua files alone.

Manual installation (alternative):

1. Close the game and use the compatible vicerpf and mod loader from your ViceHook installation (or [official vicerpf releases](https://github.com/0x000NULL/vicerpf/releases)). This requires the local game files; no modified game archive is distributed.
2. Open PowerShell in the downloaded repository folder. Substitute your actual game directory and the **same mods directory where the working Lua script lives**. Set `$vicerpf` to the actual path of vicerpf.exe:

   ```powershell
   $vicerpf = "C:\path\to\vicerpf.exe"
   $game = "D:\path\to\game"
   $mods = "D:\path\to\launcher\mods"
   $icon = (Resolve-Path .\vicehook\home-icon).Path
   & $vicerpf mod init $icon --name p4sc4l-home-icon --game $game
   & $vicerpf mod check $game $icon --mods $mods
   ```

3. **Continue only if check reports zero errors and identifies the texture as being added, not replaced.** A new-texture warning is expected. If no compatible 128 × 128 donor is available or the key exists already, stop and send the output. The game archive is large, so allow adequate disk space.
4. Install with `& $vicerpf mod install $game $icon --mods $mods`. Check the output for successful installation and confirm the mod loader is active for this launcher.
5. Set `"nativeHomeIcon": true` in the installed Lua mod's `settings.json`, start the game, and open the phone. This native texture install and display need in-game verification. If the tile is blank, set the flag back to false and reload the Lua mod. The app header still shows the artwork. To remove the archive package with the game closed, use `& $vicerpf mod uninstall $game p4sc4l-home-icon --mods $mods`.

A blank circular home tile together with the correct P4 logo in the title strip indicates that the Lua logo is working, but the game has not rendered the separate home-screen picture. In `ViceHook.log`, find the line `P4sc4l: phone screen registered; home icon=...`. If it says `default`, the custom texture is not enabled. If it says `custom (archive required)`, confirm the installer completed, the rebuilt store exists, the launcher loads the same mods directory, and the game was fully restarted. Send the registration line and installer output if the icon is still blank; the Lua registration alone cannot verify the archive is being read.

The stock placeholder remains the default until this archive step is completed; changing the shared default icon would affect other apps. See [ViceHook's phone API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html) and [vicerpf's texture-store implementation](https://github.com/0x000NULL/vicerpf/blob/main/src/ttpf.rs).

## BuckMe progress

ViceHook 0.38.0 added a restricted checking-account debit through a negative `moneyAdd` amount, plus the Lua bindings `vh.money` and `vh.money_add`. The developer tested the C++ debit on larp with a copied save and one stack; the Lua calls are not confirmed in-game. The hook refuses a debit on a mission or with multiple checking stacks (likely above $15,000), and leaves at least $1. The experimental adapter is enabled by default in v0.8.8. For preview-only testing, explicitly set `"experimentalBuckMeDebit": false` in settings.json with the game closed. The phone explicitly shows experimental real debit; both native capabilities must be ready and checking must have fee + $1. No cash fallback. The mod records payment intent before attempting a debit and accepts only exact readback. A refused debit with unchanged balance can be retried; an ambiguous result locks further offers. Inspect the game balance and log before reconciling; do not reset store.json blindly. If a crash occurs between game transactions and mod persistence, the pending marker is best-effort, not an atomic transaction. Use a disposable save to validate the real debit. The game's multi-stack limit remains. See [ViceHook release notes](https://projects.ethanaldrich.net/vicehook/README.html).

## Tests and limitations

21 Lua mock groups and the portable C++ gate test pass locally. Coverage includes timing, migration, no test button, incident state, direct sighting, HUD hiding, bridge events and performance. These are not game-engine tests. The user observed delayed response on v0.8.1; precise timing, audible alarm suppression and the v0.8.2 changes remain unverified. Phone registration, observer, badge and on-demand title creation have been split and timed; the 5 ms warning may persist, as native work cannot be guaranteed to fit the budget.

See [research](../docs/VICEHOOK_RESEARCH.md) and [project status](../PROJECT.md).

## v0.8.4 test release

See [ALARM_PHONE_RESEARCH_084.md](../docs/ALARM_PHONE_RESEARCH_084.md) for the field-test findings, exact changes, sources and test procedure. New: strict raw native result decoding, alternate validated law-key lookups, complementary per-incident dispatch controls, pursuer detection, explicit alarm-only versus dispatch-hold HUD, v6 bridge, lazy phone observer and optional `phoneMode: "native-card"` (ViceMenu quote/accept, native text cards; no home app). Persistent native Contacts, WhatUp replies and Reminders are not implemented: the documented API can read but cannot insert them. No third-party mod dependency. No claim of verified police dispatch or actual native reminder insertion. Real BuckMe remains opt-in and off by default.
