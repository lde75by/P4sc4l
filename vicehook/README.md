# P4sc4l v0.7.0 — Company-wide ViceHook integration

Offline GTA VI story mode, ViceHook 0.38.1 on VODKA Continued (game build 1.0.2.1). The player selects a banking company or payday loan chain, not a waypoint. The flat preview quote remains 10,000 BuckMe. Company-wide window logic and a HUD countdown are implemented and tested offline. An optional experimental Windows ASI implements pre-execution native deferral; the first native version is **not tested in game**. Real debit remains disabled.

The phone layer, app title/logo, and preview payment were confirmed by the user in earlier versions. v0.5.1's idle-frame performance improvements are retained. The separate native home-screen texture is still unverified in-game.

## Install / update on Windows

1. Back up your game saves; close the game. Install ViceHook from its [official releases](https://github.com/0x000NULL/vicehook/releases). Use 0.33.0 or later with ViceLua.asi; 0.38.1 is the user's tested version.
2. Download this repository ZIP. Copy the files in `vicehook/scripts/p4sc4l` directly into your existing `mods/scripts/p4sc4l` folder, replacing the source, settings and manifest files. Preserve `store.json` if you want to keep the current preview assignment; back up any personalized settings first.
3. Start in offline story mode, open ViceMenu (F4), Mods > Lua mods > Reload Lua mods if needed. Open the in-game phone and select P4sc4l.
4. Use **Up/Down and Enter**, or **D-pad Up/Down and A**, for menu navigation. Backspace / B returns or closes the custom page. The app is drawn on the actual phone screen through ViceHook's documented phone layer. F9 is no longer used because VODKA Continued reserves it.
5. Select **Select company** → **Banks** or **Payday loans** → company. No map, location picker or waypoint is necessary. Other business displays P4sc4l's refusal without payment.
6. Accept the preview quote (no real debit). After BOTH 30–60 in-game minutes and at least 60 seconds of unpaused gameplay, the mod sets the inbox + app unread badge and requests a native text message card once the game is in free roam. The request result is logged in ViceHook.log; success means queued, not guaranteed displayed.
7. For an armed preview, **Test company window** starts one random 120–300 gameplay-second countdown. **Test another branch** uses the same remaining time; no reset. Upon expiry, the existing five-game-hour cooldown begins. These buttons do not modify actual alarms.
8. The top-center HUD shows an MM:SS countdown during an active window only. Preview windows are clearly marked PREVIEW; a matching real intercepted alarm is labelled ALARM IN. It disappears on expiry. Set `showAlarmCountdown` false to hide it.
9. For experimental real-game behavior, follow the separate [native ASI build and installation](native/README.md). It requires `P4sc4lAlarm.asi` beside ViceHook.dll and `nativeAlarmHook: true`. Without it the Lua mod remains a preview. Do not hot-reload during a live window.

### Company catalogue and pricing

| Type | Companies | Fee |
|---|---|---:|
| Bank | Lombank, Fleeca, ShoreFront, Gibson Brothers Bank, Druthers State Bank | 10,000 BuckMe |
| Payday | Quick Buck, Payday Loans Store, Cash Flow | 10,000 BuckMe |
| Other | Refused | None |

The provisional company names come from community game listings ([GTABase](https://www.gtabase.com/gta-6/map/?feature=bank), [GTA6SecretMap](https://gta6secretmap.com/gta-6-map/locations/banks/), [GTA6Explore](https://gta6explore.com/guides/bank-run/)). Their native branch attribution is not complete. The user identified the traced bank as Lombank, but does not remember the branch; only that observed hash is configured. "Payday Loans Store" is a provisional company label.

Refusal: "seriously ? don´t waste your time. I sure won´t waste mine. thats not worth the hassle"

An accepted company job stays armed indefinitely until a matching alarm is deferred (native extension experimental; otherwise preview button only). Multiple matching branch requests in the shared window receive only the remaining time. No other company benefits. One assignment at a time; no cancellation or refund after acceptance; cooldown begins when the window expires, not when preparation completes. Update all Lua files and `settings.json` together. The old waypoint settings are obsolete. Preserve the store: existing paid bank/payday previews migrate to their company without payment or time changes; unrecognised old jobs stay legacy previews and cannot match a native location.

The home page reads `vh.money("checking")` if supported. The internal simulated ledger is still used for testing; no real charge is made.

### Actual alarm integration: first native observation

The user's ViceTrace.log confirmed these game-script calls:

- `VI_IS_ROBBERY_LOCATION_ALARM_ACTIVE`: initially false, then true after the alarm.
- `VI_TRIGGER_ROBBERY_LOCATION_ALARM`: observed for low 32-bit location hash `77F7D5B4` (Lombank, exact branch unknown).
- `VI_START_ROBBERY_AT_LOCATION`: not observed in this trace.

With `nativeAlarmDiagnostics: true`, an armed Lombank job reads the observed location's alarm status once per second using the read-only native. With several configured branch hashes the probe rotates through them. A transition logs `P4sc4l: native alarm observed ... active=true; observation only, no delay applied.` A native failure disables that hash for this observation session. No unverified mutation is attempted. A late observation does not consume the job or start the preview window. False does not prove a branch is loaded or the native usable; the Lua call remains to be verified on the user's runtime.

Only the confirmed Lombank hash is configured. A different branch may not be detected. Add additional observed, company-attributed hashes to `nativeLocationHashes` as eight-digit hexadecimal strings. Unknown hashes are not treated as members of a company. The pure core already implements hash resolution and the nonrenewable shared delay window for a future pre-execution adapter.

ViceHook's public [nativeWatch](https://projects.ethanaldrich.net/vicehook/README.html) observes **after** a game-native call. The v0.7.0 optional ASI instead uses the documented [C++ hook API](https://projects.ethanaldrich.net/vicehook/wiki/already-built-in.html), resolves the matching native handler for build 1.0.2.1, and queues the original player-attributed calls only for selected, mapped branches. At expiry it attempts replay via the normal native call API. This is a genuine interception implementation in source, not a confirmed gameplay effect. It must still be built for Windows and validated in a disposable game save. See [native README](native/README.md) for fail-open conditions and limitations.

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

Run `lua vicehook/tests/run.lua` with Lua 5.4 from the repository root. Or use `python3 vicehook/tests/run.py` on Linux with liblua5.4. Eighteen offline groups passed, including company selection, fixed fee, unsupported refusal, multiple branches sharing one window, native hash normalization and fail-closed lookup, migration, read-only alarm observations, timing, notifications, frame-time regression checks, cached countdown and native bridge event handling. The portable C++ alarm gate test also passes.

## Limitations

- Native phone contact and message database writes are not verified; the app and inbox are separate. The phone card is a temporary native display, not a native message thread.
- Complete native branch-to-company mapping and actual in-game validation of the experimental pre-execution alarm extension are pending. Waypoint selection is no longer required.
- No real BuckMe charge or native save-slot synchronization. The new ASI performs attempted native deferral only if installed and attached; real alarm behavior and deferred replay are not yet verified.
- The prototype does not modify actual police or real-world systems. The optional artwork package adds a texture to a rebuilt UI store in the mods folder, not the original game archive.

See [research](../docs/VICEHOOK_RESEARCH.md).
