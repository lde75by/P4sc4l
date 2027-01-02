# P4sc4l

## ViceHook v0.8.8 — conversations, real BuckMe and shorter timer

[Install the release](vicehook/README.md) | [v0.8.8 changelog and test guide](docs/PHONE_PAYMENT_088.md)

The user confirmed v0.8.7 alarm and police-delay gameplay works well. The same interception, dispatch, replay and cleanup logic is frozen. New assignments use a random 90–240 gameplay-second window. Flat 10,000 actual BuckMe checking debit is enabled by default through the existing experimental, verified-delta adapter; no simulated fallback on failure. The redesigned custom phone app provides separate persistent conversation threads and removes the custom home-screen title overlay. Both the Lua folder **and** ASI must be replaced for the new timer minimum. In-game debit and new UI still require a test.

## v0.8.7 — phone-first, dispatch frozen

[Research, implementation and freeze policy](docs/PHONE_FREEZE_087.md). The default P4sc4l phone app is restored; ViceMenu is no longer needed. Deferred first-use discovery, limited focus polling, cached badges and reusable layers reduce UI work. The native engine and mechanics modules are locked to v0.8.6; release uses the original ASI (protocol v8). Runtime wiring and gameplay defaults are checked by the dispatch freeze CI gate. Actual in-game performance and complete dispatch interception remain unverified.

## v0.8.6 — early dispatch restriction and evidence

[Research, implementation and test guide](docs/ALARM_DISPATCH_086.md). v8 protocol, replace Lua and ASI together. Experimental pre-incident local spawn restriction using an owned game handle; native dispatch-order evidence; read-only early report/dispatch/element probes; alternate alarm flag notification. A confirmed held robbery report is required for a visible countdown; a setter request or local spawn restriction alone is not proof of police delay. Default native-card mode avoids custom app initialization. Set phoneMode to app to retain the old tile. Native contact registration and universal engine interception remain unresolved. Offline disposable save only.

## v0.8.5 — alarm notices and phone replies

See [research and test guide](docs/PHONE_ALARM_085.md). v7 matching Lua/ASI required. Notifications distinguish actual intercepted versus passed-through player-related robbery report calls; known bank sites use the requested Bank wording. In the app, Text P4sc4l shows the 10k quote with both reply choices. Optional native-card mode opens the same reply choices from an incoming phone text without an app tile; request through ViceMenu. Persistent native Contacts and messaging are not supported by the verified runtime. Real payment remains opt-in, game behavior unverified.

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

## v0.8.4 test release

See [ALARM_PHONE_RESEARCH_084.md](docs/ALARM_PHONE_RESEARCH_084.md) for the field-test findings, exact changes, sources and test procedure. New: strict raw native result decoding, alternate validated law-key lookups, complementary per-incident dispatch controls, pursuer detection, explicit alarm-only versus dispatch-hold HUD, v6 bridge, lazy phone observer and optional `phoneMode: "native-card"` (ViceMenu quote/accept, native text cards; no home app). Persistent native Contacts, WhatUp replies and Reminders are not implemented: the documented API can read but cannot insert them. No third-party mod dependency. No claim of verified police dispatch or actual native reminder insertion. Real BuckMe remains opt-in and off by default.
