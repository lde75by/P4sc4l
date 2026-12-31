# P4sc4l v0.4.1 — ViceHook integration preview

This is a direct ViceHook Lua mod for offline GTA VI story mode on the documented Xbox Series 1.0.2.1 build under a supported PC runtime layer. The v0.2 phone tile, full-screen alert dialogue and payment preview were verified by the user on VODKA Continued with ViceHook 0.38.1. The user confirmed the v0.3 app renders in the phone screen on ViceHook 0.38.1. v0.4 adds the original P4 logo and an optional independent home-tile texture. The user confirmed the logo appears in the selected-app title; the native tile still requires the separate archive package. v0.4.1 removes the map-state gate from waypoint validation and adds native-read diagnostics.

## Install / update on Windows

1. Back up your game saves; close the game. Install ViceHook from its [official releases](https://github.com/0x000NULL/vicehook/releases). Use 0.33.0 or later with ViceLua.asi; 0.38.1 is the user's tested version.
2. Download this repository ZIP. Copy the files in `vicehook/scripts/p4sc4l` directly into your existing `mods/scripts/p4sc4l` folder, replacing the source, settings and manifest files. Preserve `store.json` if you want to keep the current preview assignment; back up any personalized settings first.
3. Start in offline story mode, open ViceMenu (F4), Mods > Lua mods > Reload Lua mods if needed. Open the in-game phone and select P4sc4l.
4. Use **Up/Down and Enter**, or **D-pad Up/Down and A**, for menu navigation. Backspace / B returns or closes the custom page. The app is drawn on the actual phone screen through ViceHook's documented phone layer. F9 is no longer used because VODKA Continued reserves it.
5. Call or Text → choose category → close the phone → **open the regular game map manually** → set a new waypoint → close the map fully and reopen P4sc4l. A changed waypoint is sufficient; Lua no longer needs to observe the map being open. The mod reads the waypoint and displays the simulated quote. If it does not, choose Check waypoint and send the P4sc4l waypoint baseline/check lines from ViceHook.log. No direct RydeMe-style automatic map-open API is verified. It does not book a ride.
6. Accept the simulated payment. After 30–60 in-game minutes, the mod sets the inbox + app unread badge and requests a native text message card once the game is in free roam. The request result is logged in ViceHook.log. A successful card request is not proof that the game rendered it.
7. Test alarm only exercises the preview timer. It does not change any actual alarm or wanted level.

Optional tester-supplied x/y/z fields in the settings location catalogue draw native map markers and require a waypoint within 100 game metres of a configured marker. The default locations have no actual game coordinates: selecting a waypoint tests the interaction but does not identify a real business. Native game save-slot integration is still pending; one mod-specific store is shared across the leads.

## Logo on the phone home screen (optional native texture)

The normal Lua update includes `logo.png` and displays it in the app header and in the title strip when the tile is focused. No archive mod is required for those two placements. For the actual home tile, ViceHook expects a game UI picture key rather than a PNG file. The optional [home-icon package](home-icon/) adds the original 128 × 128 logo under a private key, `66d55e93e992f9eb`, without intentionally replacing any stock icon.

**Easy installation:** with the game closed and the Lua update copied, double-click `vicehook/Install-HomeIcon.cmd` from the extracted repository. Enter your game, launcher mods and ViceRPF executable paths when prompted. The script runs the local archive check, requires confirmation, installs the texture and enables `nativeHomeIcon` in the installed settings only after successful installation. It backs up settings and does not touch the assignment store. The installer has not been run on Windows here.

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

The stock placeholder remains the default until this archive step is completed; changing the shared default icon would affect other apps. See [ViceHook's phone API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html) and [vicerpf's texture-store implementation](https://github.com/0x000NULL/vicerpf/blob/main/src/ttpf.rs).

## BuckMe progress

ViceHook 0.38.0 added a restricted checking-account debit through a negative `moneyAdd` amount, plus the Lua bindings `vh.money` and `vh.money_add`. The developer tested the C++ debit on larp with a copied save and one stack; the Lua calls are not confirmed in-game. The hook refuses a debit on a mission or with multiple checking stacks (likely above $15,000), and leaves at least $1. A real charge is still disabled in P4sc4l until the debit, exact balance change, persistence and actual alarm service have all been tested. See [ViceHook release notes](https://projects.ethanaldrich.net/vicehook/README.html).

## Test

Run `lua vicehook/tests/run.lua` with Lua 5.4 from the repository root. Or use `python3 vicehook/tests/run.py` on Linux with liblua5.4. Eleven offline groups passed, including waypoint validation even without map frames, stale/missing waypoints, native read failure and retry, both icon keys, logo fallback and deferred notification.

## Limitations

- Native phone contact and message database writes are not verified; the app and inbox are separate. The phone card is a temporary native display, not a native message thread.
- Real business IDs, automatic opening of the game's exact map view and actual map selection binding are pending.
- No real BuckMe charge, location-specific robbery alarm hook, or game save-slot synchronization.
- The prototype does not modify police or real-world systems. The optional artwork package adds a texture to a rebuilt UI store in the mods folder, not the original game archive.

See [research](../docs/VICEHOOK_RESEARCH.md).
