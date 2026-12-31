# Windows installation (prototype)

1. Install the official [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0).
2. On the repository page select **Code → Download ZIP** and extract it, or clone the repository.
3. Open PowerShell in the extracted repository root.
4. Verify `dotnet --list-sdks` includes 8.0, then run:

```powershell
dotnet run --project src/P4sc4l.Simulator/P4sc4l.Simulator.csproj
```

This launches a console simulator. It requires no game installation. Do not copy the prototype into a GTA installation directory.

## Simulated end-to-end example

Enter each command on a new line:

```text
call
category Bank
map bank-a
accept
advance 60 0
inbox
switch
alarm bank-a
status
advance 0 300
status
advance 300 0
status
quit
```

After paying, the first advance uses the maximum preparation time to guarantee readiness. The next advance uses the maximum alarm delay; the last advance completes the five-hour minimum cooldown. The actual randomly selected delay is deliberately not shown. `text` is an alternative to `call`. `decline` only works before payment. Try `alarm jewel-a` with a bank assignment to verify unrelated locations remain unaffected.

The simulation starts with 50,000 currency units and synthetic coordinates. `advance <game-min> <real-sec>` advances independent virtual clocks instantly; it does not wait in wall-clock time. `switch` toggles the protagonist without creating a new assignment.

## Configure and persist

Edit `config/settings.json` and `config/dialogue.en.json` in the source tree, then rerun the project; the build copies them beside the executable. Settings changes affect new assignments; purchased preparation and delay values are already fixed. Cooldown length is read at effect completion. The simulator saves to `sim-save/` relative to the working directory. To use a separate save:

```powershell
dotnet run --project src/P4sc4l.Simulator/P4sc4l.Simulator.csproj -- sim-save-second
```

Do not edit saves while running. Deleting a simulator save folder resets that simulated playthrough and is not an in-game cancellation feature.

## Build and tests

```powershell
dotnet build src/P4sc4l.Simulator/P4sc4l.Simulator.csproj -c Release
dotnet run --project tests/P4sc4l.Tests/P4sc4l.Tests.csproj -c Release
```

Optional Windows x64 standalone simulator publish (requires runtime packs to be available):

```powershell
dotnet publish src/P4sc4l.Simulator/P4sc4l.Simulator.csproj -c Release -r win-x64 --self-contained true
```

Run the resulting simulator EXE within its publish folder, keeping the config folder alongside it. This is still not an installable GTA VI mod.
