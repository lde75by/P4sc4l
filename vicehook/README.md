# P4sc4l v0.3 — ViceHook integration preview

This is a direct ViceHook Lua mod for offline GTA VI story mode on the documented Xbox Series 1.0.2.1 build under a supported PC runtime layer. The v0.2 phone tile, full-screen alert dialogue and payment preview were verified by the user on VODKA Continued with ViceHook 0.38.1. The v0.3 phone layer and waypoint flow are implemented and offline-tested, but not yet verified in-game.

## Install / update on Windows

1. Back up your game saves; close the game. Install ViceHook from its [official releases](https://github.com/0x000NULL/vicehook/releases). Use 0.33.0 or later with ViceLua.asi; 0.38.1 is the user's tested version.
2. Download this repository ZIP. Copy the files in `vicehook/scripts/p4sc4l` directly into your existing `mods/scripts/p4sc4l` folder, replacing the source, settings and manifest files. Preserve `store.json` if you want to keep the current preview assignment; back up any personalized settings first.
3. Start in offline story mode, open ViceMenu (F4), Mods > Lua mods > Reload Lua mods if needed. Open the in-game phone and select P4sc4l.
4. Use **Up/Down and Enter**, or **D-pad Up/Down and A**, for menu navigation. Backspace / B returns or closes the custom page. The app is drawn on the actual phone screen through ViceHook's documented phone layer. F9 is no longer used because VODKA Continued reserves it.
5. Call or Text → choose category → close the phone → **open the regular game map manually** → set a new waypoint → close the map and reopen P4sc4l. The mod reads the actual waypoint and displays the simulated quote. No direct RydeMe-style automatic map-open API is verified. It does not book a ride.
6. Accept the simulated payment. After 30–60 in-game minutes, the mod sets the inbox + app unread badge and requests a native text message card once the game is in free roam. The request result is logged in ViceHook.log. A successful card request is not proof that the game rendered it.
7. Test alarm only exercises the preview timer. It does not change any actual alarm or wanted level.

Optional tester-supplied x/y/z fields in the settings location catalogue draw native map markers and require a waypoint within 100 game metres of a configured marker. The default locations have no actual game coordinates: selecting a waypoint tests the interaction but does not identify a real business. Native game save-slot integration is still pending; one mod-specific store is shared across the leads.

## Test

Run `lua vicehook/tests/run.lua` with Lua 5.4 from the repository root. Or use `python3 vicehook/tests/run.py` on Linux with liblua5.4. Five offline groups passed including the mocked native phone screen, map waypoint return and deferred notification.

## Limitations

- Native phone contact and message database writes are not verified; the app and inbox are separate. The phone card is a temporary native display, not a native message thread.
- Real business IDs, automatic opening of the game's exact map view and actual map selection binding are pending.
- No real BuckMe charge, location-specific robbery alarm hook, or game save-slot synchronization.
- The prototype does not modify police, real-world systems or game files.

See [research](../docs/VICEHOOK_RESEARCH.md).
