# P4sc4l v0.5.2 — ViceHook integration preview

This is a direct ViceHook Lua mod for offline GTA VI story mode on the documented Xbox Series 1.0.2.1 build under a supported PC runtime layer. The v0.2 phone tile, full-screen alert dialogue and payment preview were verified by the user on VODKA Continued with ViceHook 0.38.1. The user confirmed the v0.3 app renders in the phone screen on ViceHook 0.38.1. v0.4 adds the original P4 logo and an optional independent home-tile texture. The user confirmed the logo appears in the selected-app title; the native tile still requires the separate archive package. v0.5 adds map-first target classification, risk bands, a read-only live checking balance and preparation timing safeguards.

v0.5.1 addresses the ViceHook 0.38.1 frame-time warning reported by the user. Idle frames now return before querying game APIs; inactive phone focus and failed layer-display retries are checked every 150 ms, and countdown/card work only runs when needed. The open app still consumes navigation input per frame. Offline tests verify API-call counts, retries and layer cleanup, but actual frame time has not been measured in-game.

v0.5.2 replaces variable pricing with a flat 10,000 BuckMe quote for banks and payday loan businesses only. Other or unrecognised targets receive the custom refusal without an offer, simulated payment or cooldown. Existing paid preview jobs are preserved; the new eligibility and price apply to new requests.

## Install / update on Windows

1. Back up your game saves; close the game. Install ViceHook from its [official releases](https://github.com/0x000NULL/vicehook/releases). Use 0.33.0 or later with ViceLua.asi; 0.38.1 is the user's tested version.
2. Download this repository ZIP. Copy the files in `vicehook/scripts/p4sc4l` directly into your existing `mods/scripts/p4sc4l` folder, replacing the source, settings and manifest files. Preserve `store.json` if you want to keep the current preview assignment; back up any personalized settings first.
3. Start in offline story mode, open ViceMenu (F4), Mods > Lua mods > Reload Lua mods if needed. Open the in-game phone and select P4sc4l.
4. Use **Up/Down and Enter**, or **D-pad Up/Down and A**, for menu navigation. Backspace / B returns or closes the custom page. The app is drawn on the actual phone screen through ViceHook's documented phone layer. F9 is no longer used because VODKA Continued reserves it.
5. Select **Select target on map** → close the phone → open the regular game map manually → set a new waypoint at a supported business → close the map fully and reopen P4sc4l. The mod identifies the closest catalogued business and offers a flat 10,000 BuckMe quote only for banks and paydays. Unknown or unsupported targets receive the refusal; ambiguous points prompt a more precise waypoint. Automatic RydeMe-style map opening is still unverified.
6. Accept the preview quote (no real debit). After BOTH 30–60 in-game minutes and at least 60 seconds of unpaused gameplay, the mod sets the inbox + app unread badge and requests a native text message card once the game is in free roam. The request result is logged in ViceHook.log. A successful card request is not proof that the game rendered it.
7. Test alarm only exercises the preview timer. It does not change any actual alarm or wanted level.

### Target catalogue and flat pricing

The default settings keep 14 provisional fictional GTA VI business locations sourced from the community game-coordinate listings [banks](https://gta6help.com/map/banks/), [payday loans](https://gta6help.com/map/payday-loans/), and [jewelry stores](https://gta6help.com/map/jewelry-stores/), credited to GTAVIMap by jeanropke via GTA6Help. Only the four banks and five payday loan locations are eligible; the five jewelry locations are retained for classification and rejection, not offers. Coordinate compatibility and completeness are unverified. A waypoint within 40 game metres is matched to the closest listed location, unless another is within 5 metres of the same distance. Optional verified elevation (`z`) enables additional markers for eligible businesses.

| Type | Quote |
|---|---:|
| Payday | 10,000 BuckMe |
| Bank | 10,000 BuckMe |
| Other or unrecognised target | Refused |

Refusal dialogue: "seriously ? don´t waste your time. I sure won´t waste mine. thats not worth the hassle"

The map selection stays open for another attempt; no quote, payment, assignment or cooldown is created by a refusal. A valid business missing from the provisional catalogue will also be refused until its correct game coordinates are added. Update `settings.json` with the Lua scripts: the new `fee` field replaces the old risk bands. Keep the existing store when updating; previous paid preview assignments are preserved at their original terms. Native save-slot integration is still pending.

The home page uses `vh.money("checking")` if supported, with an unavailable fallback rather than a made-up live balance. The internal simulated ledger is still used for testing; no real charge is made until the actual effect and debit are validated.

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

## Test

Run `lua vicehook/tests/run.lua` with Lua 5.4 from the repository root. Or use `python3 vicehook/tests/run.py` on Linux with liblua5.4. Seventeen offline groups passed, including target classification, flat pricing and unsupported/unknown target refusals, old-inbox migration, separate timing gates, waypoint failure and retry, native icon marker preservation, and notification scheduling, idle frame API-call counts and throttled layer retries.

## Limitations

- Native phone contact and message database writes are not verified; the app and inbox are separate. The phone card is a temporary native display, not a native message thread.
- Real business IDs, automatic opening of the game's exact map view and actual map selection binding are pending.
- No real BuckMe charge, location-specific robbery alarm hook, or game save-slot synchronization.
- The prototype does not modify actual police or real-world systems. The optional artwork package adds a texture to a rebuilt UI store in the mods folder, not the original game archive.

See [research](../docs/VICEHOOK_RESEARCH.md).
