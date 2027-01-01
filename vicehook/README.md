# P4sc4l v0.8.0 — Central dispatch

Offline GTA VI story mode, ViceHook 0.38.1 / VODKA Continued (game build 1.0.2.1). This replaces company selection with one central fictional police-dispatch assignment. The flat preview quote remains 10,000 BuckMe.

## Install / update on Windows

1. Close the game and back up your saves, installed mod and `store.json`. Keep the old v0.7.0 release if you want to roll back. Install ViceHook with ViceLua.asi from its [official releases](https://github.com/0x000NULL/vicehook/releases).
2. In the release ZIP, copy `scripts/p4sc4l` into the existing `mods/scripts/p4sc4l` folder (or `vicehook/scripts/p4sc4l` from the source ZIP). Replace all shipped Lua files, settings and manifest; preserve your store and home-icon marker. The old `alarm_probe.lua` is unused and can be removed.
3. If using the experimental native integration, replace the old `P4sc4lAlarm.asi` beside ViceHook.dll with the new release ASI. The v0.7 protocol is intentionally incompatible. See [native README](native/README.md). Do not reload during a native window.
4. Open the in-game phone, select P4sc4l and choose **Disrupt police dispatch**, then **Accept preview**. Use D-pad/Up/Down and A/Enter; B/Backspace returns. No company, map or waypoint selection.
5. Wait for 30–60 game minutes and at least 60 seconds of gameplay. The ready message is placed in the inbox and a native card is requested in free roam.
6. In preview, **Test dispatch window** starts one random 120–300 gameplay-second countdown. **Test another report** shares the remaining time without renewing. The HUD disappears at expiry and a five-game-hour cooldown starts. No charge or game alarm changes occur in preview.
7. Optional live ASI: when attached on the known game build, the first supported player-attributed robbery alarm attempts to activate the real window. Other types of emergency calls have not been identified and remain unaffected. The HUD labels intercepted alarm windows ALARM IN and preview windows DISPATCH PREVIEW. Set `showAlarmCountdown` false to hide it.

## Gameplay and limits

- One paid assignment at a time; no cancellation or refund after acceptance. Ready jobs have no expiry before their first qualifying event. Both protagonists share the mod-local state.
- Direct police sightings are deliberately outside the dispatch rule; no wanted-level or police AI global suppression is applied.
- The citywide scope is a gameplay rule. The current native extension only supports the previously observed game robbery alarm native, without bank or branch filtering. Full emergency-call coverage is pending an identified, validated game-native dispatch entry point. Native behavior remains untested in the game.
- Paid preparing or armed v0.7.0 previews migrate to the dispatch assignment without another debit. Previously active company windows enter cooldown rather than silently upgrading into an active citywide window. Restore the backed-up store to roll back.
- The app reads `vh.money("checking")` when available, but still uses the simulated ledger for payment. Actual BuckMe debit is disabled.
- The future custom mission unlock remains optional. No ATM gameplay was added.

## Logo on the phone home screen (optional native texture)

The normal Lua update includes `logo.png` and displays it in the app header and in the title strip when the tile is focused. No archive mod is required for those two placements. For the actual home tile, ViceHook expects a game UI picture key rather than a PNG file. The optional [home-icon package](home-icon/) adds the original 128 × 128 logo under a private key, `66d55e93e992f9eb`, without intentionally replacing any stock icon.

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

ViceHook 0.38.0 added a restricted checking-account debit through a negative `moneyAdd` amount, plus the Lua bindings `vh.money` and `vh.money_add`. The developer tested the C++ debit on larp with a copied save and one stack; the Lua calls are not confirmed in-game. The hook refuses a debit on a mission or with multiple checking stacks (likely above $15,000), and leaves at least $1. A real charge is still disabled in P4sc4l until the debit, exact balance change, persistence and actual alarm service have all been tested. See [ViceHook release notes](https://projects.ethanaldrich.net/vicehook/README.html).

## Tests and limitations

Run `lua vicehook/tests/run.lua` (Lua 5.4) or `python3 vicehook/tests/run.py` on Linux. Tests cover citywide window rules, preparation, balance, migration, direct-officer exclusion in the core, UI, HUD, event protocol and performance. C++ tests cover the robbery alarm gate. These are not game-engine tests. General dispatch, native replay, live BuckMe debit, phone contact/message database, home-screen texture and save-slot isolation remain unverified.

See [research](../docs/VICEHOOK_RESEARCH.md) and [project status](../PROJECT.md).
