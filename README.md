# P4sc4l

## ViceHook v0.8.1 — experimental police dispatch

[Install the release](vicehook/README.md). Purchase the citywide assignment for 10,000 simulated BuckMe; preparation is now 60–120 unpaused real seconds, followed by one 120–300 second extra window and five-game-hour cooldown. The test button is removed from the phone; only live adapter events start the HUD. The new ASI/Lua v3 bridge logs native availability and arm acknowledgement. The new experimental incident adapter requests that the player's newly created wanted incident stop dispatching additional units, restoring the setting at expiry or direct police sighting. It does not erase wanted stars or remove existing officers. Neither actual response delay nor universal emergency reports are proven in game. Payment remains simulated. See [native details](vicehook/native/README.md).

## Original C# v0.1.0 prototype (historical rules)

The C# simulator is retained as the original prototype. Current gameplay rules are maintained in the ViceHook Lua version above.

A standalone, original C# gameplay-mod **prototype** for a future GTA VI single-player integration. It is not a GTA VI mod binary and cannot be loaded into the game today. No Rockstar source, assets, native function addresses, game memory access, network access, or real-world security functionality are included.

## Features

| Requirement | Prototype |
|---|---|
| Phone contact P4sc4l; call or text | Simulated contact and dialogue |
| Banks, paydays, high-end jewelers | Synthetic map markers filtered by category |
| BuckMe payment | Random 10,000–15,000 simulated currency, explicit acceptance |
| Preparation | Random 30–60 in-game minutes |
| Confirmation | Exact requested text message; inbox persisted |
| Effect | Additional 120–300 real gameplay seconds, at selected fictional location only |
| Assignment | Single-use; no expiration while armed; no paid cancellation or refund |
| Cooldown | At least 300 in-game minutes after effect ends |
| Lucia and Jason | Shared assignment, payment and cooldown |
| Normal police response | Adapter returns only an extra alarm delay; simulator dispatches a normal alarm |
| Availability | Immediate by default; optional mission unlock hook |
| Dialogue | Editable English JSON; other languages and voice acting extensible |
| Settings | External JSON; no in-game settings menu |
| Persistence | JSON assignment, simulated wallet, clocks, inbox and scheduled events |
| Dependencies | .NET 8 SDK only; no third-party NuGet packages |

## Run

See [Windows installation and simulation guide](docs/INSTALLATION.md). From a terminal at the repository root:

```powershell
dotnet run --project src/P4sc4l.Simulator/P4sc4l.Simulator.csproj
dotnet run --project tests/P4sc4l.Tests/P4sc4l.Tests.csproj
```

The automated test executable exits with code 1 on failure. GitHub Actions is configured to build the simulator and run the test suite on Windows. Local build/test execution requires a .NET 8 SDK.

## Architecture

- **Core**: deterministic lifecycle with injected clocks, RNG, state store and game adapter.
- **Game adapter**: contracts for contact, dialogue, category/map markers, currency, text and optional mission unlock. The host forwards a fictional alarm event and schedules normal response using the returned extra delay.
- **Persistence**: JSON state store, atomic replacement of individual files, stable payment and message identifiers.
- **Dialogue**: independent data file; future voice output can be implemented in the adapter.
- **Configuration**: JSON rules with validation.

See [integration contract and limitations](docs/INTEGRATION.md).

## Status

Implemented source and automated test cases are intended for the simulated prototype only. The separate ViceHook integration above implements phone UI, clock and citywide dispatch assignment previews with an experimental robbery-alarm hook. Native BuckMe debit, save slots, actual alarm callbacks and mission APIs remain **pending** validation. No playable GTA VI release or compatibility claim is made.
