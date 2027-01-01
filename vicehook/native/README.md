# P4sc4lAlarm — experimental native extension

This optional Windows x64 ASI is a first live, **unverified in game** implementation, not a simulator. It targets the native alarm call observed in the user's ViceTrace.log on GTA VI build 1.0.2.1 / ViceHook 0.38.1. Normal alarm behavior remains the default if the plugin is absent, cannot attach, the selected branch is unmapped, or the actor does not match the current player.

## Build and installation

1. Download the matching P4sc4l repository ZIP and replace the Lua files under `mods/scripts/p4sc4l` (preserve the assignment store).
2. On GitHub, open **Actions → Build and test → latest successful run** and download the artifact `P4sc4lAlarm-Windows-x64`, if available. Alternatively build with Visual Studio C++ Build Tools and CMake in a Windows developer terminal:

   ```powershell
   cmake -S vicehook/native -B vicehook/native/build -A x64
   cmake --build vicehook/native/build --config Release
   ctest --test-dir vicehook/native/build -C Release --output-on-failure
   ```

3. With the game closed, place only `P4sc4lAlarm.asi` beside `ViceHook.dll`, not inside the Lua script folder. Confirm `nativeAlarmHook` is true in installed settings.json. Keep `showAlarmCountdown` true for the HUD. Use a disposable story-mode test save and back up your saves first.
4. Start the game, check ViceHook.log for `P4sc4lAlarm: experimental native detour installed.` If it reports unsupported/conflicting, stop; no live hook is available. Do not trace the same native concurrently, and do not reload plugins or mods during an active live window.
5. Select Lombank and wait for confirmation. A matching **player-attributed** alarm at the previously traced internal branch ID `77F7D5B4` should begin the HUD countdown. An alarm at a different branch is not intercepted yet. The user's exact branch was not identified; a passed-through alarm diagnostic gives the observed hash and actor-match status. Please keep the log.
6. Verify normal alarm activation after the timer, no effect at other locations, and no crash, unusual wanted behavior or save issues. If anything is wrong, quit and remove the ASI or set `nativeAlarmHook` false with the game closed. Real BuckMe payments remain disabled.

## Design

- Resolves the handler by scanning the game image's function records for the native's embedded ID, restricted to the known PE timestamp. The resolver is adapted from [ViceHook v0.38.1](https://github.com/0x000NULL/vicehook/blob/v0.38.1/src/core.cpp), MIT; see LICENSE-ViceHook.txt. It refuses ambiguity, unsupported game versions and hook installation failures; the supported hookInstall API checks the live prologue.
- No hard-coded game memory address, no game archive modifications, and no global police or wanted-level changes.
- The detour accepts only the expected three scalar cells (location and two entity cells), one selected company's exact mapped hashes, and a sampled current player entity. Other calls go directly to the original. It uses a fixed queue, deduplicates location hashes, and never sleeps or calls game functions on a native worker thread.
- The first queued alarm activates the Lua shared window through ViceHook's documented event bus. Subsequent matching locations are queued within the same window. Lua's pause-aware countdown sends release at expiry; an independent runtime watchdog expires abandoned controls and prevents a window from renewing. The plugin attempts replay through nativeCall on its script fiber, bypassing its own detour. The actual engine acceptance of a deferred call, correct actor signature and all other police-report routes need testing.
- If the protagonist changes or dies, a stale entity is not replayed; the window ends rather than guessing a new actor. Queue state is intentionally not persisted across process restarts. Full plugin hot reload during a native window may discard queued calls because unload is not a script fiber; **avoid it** until this has been validated. The Lua mod conservatively enters cooldown when loading an interrupted native window. This is not a production-ready alarm service.
- Native read-only observation remains separate and cannot trigger the effect. The preview button still works with no ASI; it intentionally labels the timer PREVIEW.
- Only one Lombank branch hash is observed so far. Mapping all branches, validating the actual behavior and preserving normal response for other alarm paths are outstanding.

## Tests

`alarm_gate_test.cpp` tests matching, two branches, deduplication, rejection of other actors and locations, no extension, expiry/release and no re-arm of a consumed token. Lua mock tests cover the event bridge and countdown, including no timer before activation. These are not game-engine tests. Windows builds are configured in GitHub Actions; portable gate tests can also run with a C++17 compiler.
