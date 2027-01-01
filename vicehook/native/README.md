# P4sc4lAlarm — experimental native extension

This optional Windows x64 ASI is an experimental citywide robbery-alarm adapter, **unverified in game**, not a simulator. It targets the native alarm call observed in the user's ViceTrace.log on GTA VI build 1.0.2.1 / ViceHook 0.38.1. Normal alarm behavior remains the default if the plugin is absent, cannot attach, the location ID is zero, or the actor does not match the current player.

## Build and installation

1. Download the matching P4sc4l repository ZIP and replace the Lua files under `mods/scripts/p4sc4l` (preserve the assignment store).
2. Use `P4sc4lAlarm.asi` from the matching v0.8.0 release asset. Alternatively build with Visual Studio C++ Build Tools and CMake in a Windows developer terminal:

   ```powershell
   cmake -S vicehook/native -B vicehook/native/build -A x64
   cmake --build vicehook/native/build --config Release
   ctest --test-dir vicehook/native/build -C Release --output-on-failure
   ```

3. With the game closed, place only `P4sc4lAlarm.asi` beside `ViceHook.dll`, not inside the Lua script folder. Confirm `nativeAlarmHook` is true in installed settings.json. Keep `showAlarmCountdown` true for the HUD. Use a disposable story-mode test save and back up your saves first.
4. Start the game, check ViceHook.log for `P4sc4lAlarm: experimental citywide robbery alarm detour installed; general dispatch unverified.` If it reports unsupported/conflicting, stop; no live hook is available. Do not trace the same native concurrently, and do not reload plugins or mods during an active live window.
5. Select **Disrupt police dispatch** and wait for confirmation. A supported player-attributed robbery alarm at any location should begin the countdown; the existing trace confirms only one native route. Check the log and observe whether normal alarm behavior resumes afterward.
6. Other emergency-call routes and officer sightings are not intercepted. Check for normal behavior and crashes in a disposable save. If something is wrong, quit and remove the ASI or disable `nativeAlarmHook`. Real BuckMe payments remain disabled.

## Design

- Resolves the handler by scanning the game image's function records for the native's embedded ID, restricted to the known PE timestamp. The resolver is adapted from [ViceHook v0.38.1](https://github.com/0x000NULL/vicehook/blob/v0.38.1/src/core.cpp), MIT; see LICENSE-ViceHook.txt. It refuses ambiguity, unsupported game versions and hook installation failures; the supported hookInstall API checks the live prologue.
- No hard-coded game memory address, no game archive modifications, and no global police or wanted-level changes.
- The detour accepts only the expected three scalar cells (location and two entity cells), a nonzero location ID, and a sampled current player entity. Other calls go directly to the original. It uses a fixed queue, deduplicates location hashes, and never sleeps or calls game functions on a native worker thread.
- The first queued alarm activates the Lua shared window through ViceHook's documented event bus. Subsequent supported locations are queued within the same window. Lua's pause-aware countdown sends release at expiry; an independent runtime watchdog expires abandoned controls and prevents a window from renewing. The plugin attempts replay through nativeCall on its script fiber, bypassing its own detour. The actual engine acceptance of a deferred call, correct actor signature and all other police-report routes need testing.
- If the protagonist changes or dies, a stale entity is not replayed; the window ends rather than guessing a new actor. Queue state is intentionally not persisted across process restarts. Full plugin hot reload during a native window may discard queued calls because unload is not a script fiber; **avoid it** until this has been validated. The Lua mod conservatively enters cooldown when loading an interrupted native window. This is not a production-ready alarm service.
- The legacy branch observation code is no longer used. The preview button still works with no ASI; it intentionally labels the timer DISPATCH PREVIEW.
- Only the robbery-alarm native is observed so far. A universal central dispatch hook and civilian emergency-call route are not established. This adapter does not claim to intercept those routes. The v2 event protocol prevents old binaries from arming new jobs.

## Tests

`alarm_gate_test.cpp` tests matching, multiple locations, deduplication, rejection of other actors and zero location IDs, no extension, expiry/release and no re-arm of a consumed token. Lua mock tests cover the event bridge and countdown, including no timer before activation. These are not game-engine tests. Windows builds are configured in GitHub Actions; portable gate tests can also run with a C++17 compiler.
