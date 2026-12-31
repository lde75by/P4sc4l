# Install only the original home-screen texture; preserve the existing Lua save.
# Run with the game closed, from the extracted P4sc4l repository.
param(
    [string]$Game,
    [string]$Mods,
    [string]$Vicerpf
)
$ErrorActionPreference = 'Stop'
function Ask-Path([string]$Value, [string]$Prompt, [string]$Kind) {
    if (-not $Value) { $Value = Read-Host $Prompt }
    $Value = $Value.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $Value -PathType $Kind)) {
        throw "Path not found: $Value"
    }
    return (Resolve-Path -LiteralPath $Value).Path
}
function Run-Vicerpf([string[]]$Arguments) {
    # Capture ordinary output and print it so failures remain visible to the player.
    $output = & $script:Vicerpf @Arguments
    $code = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }
    if ($code -ne 0) { throw "ViceRPF exited with code $code. Stop and send the output." }
    return ($output -join "`n")
}
try {
    Write-Host "P4sc4l home-screen icon installer"
    if ((Read-Host "Close GTA VI and confirm it is closed (YES)") -cne 'YES') { throw 'Cancelled.' }
    $Game = Ask-Path $Game 'Full GTA VI game folder' Container
    $Mods = Ask-Path $Mods 'Full launcher mods folder (contains scripts\p4sc4l)' Container
    $settings = Join-Path $Mods 'scripts\p4sc4l\settings.json'
    if (-not (Test-Path -LiteralPath $settings -PathType Leaf)) { throw 'Install the P4sc4l Lua update first; settings.json was not found.' }
    $config = Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json
    if (-not $Vicerpf) {
        $command = Get-Command vicerpf.exe -ErrorAction SilentlyContinue
        if ($command) { $Vicerpf = $command.Source }
        foreach ($candidate in @((Join-Path $Mods 'vicerpf.exe'), (Join-Path (Split-Path $Mods -Parent) 'vicerpf.exe'))) {
            if (-not $Vicerpf -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { $Vicerpf = $candidate }
        }
    }
    $Vicerpf = Ask-Path $Vicerpf 'Full path to vicerpf.exe' Leaf
    $package = Join-Path $PSScriptRoot 'home-icon'
    if (-not (Test-Path -LiteralPath (Join-Path $package 'vicerpf-mod.json'))) { throw 'Extract the entire repository ZIP first.' }
    # The source package is rebuilt against the user's local game, never the original archive.
    $null = Run-Vicerpf @('mod','init',$package,'--name','p4sc4l-home-icon','--game',$Game)
    $check = Run-Vicerpf @('mod','check',$Game,$package,'--mods',$Mods)
    if ($check -notmatch 'no such texture, so it is added as 66d55e93e992f9eb') {
        throw 'Cannot confirm this is a NEW texture. No installation was attempted. Send the check output.'
    }
    if ((Read-Host 'Install the independent texture into the selected mods folder? (YES)') -cne 'YES') { throw 'Cancelled.' }
    $null = Run-Vicerpf @('mod','install',$Game,$package,'--mods',$Mods)
    $store = Join-Path $Mods 'rpf\data\ttdb\ui\ttdb_ui.ttpf'
    if (-not (Test-Path -LiteralPath $store -PathType Leaf)) {
        throw 'ViceRPF reported success but the rebuilt UI texture store was not found in the selected mods folder.'
    }
    # Do not change settings until the archive install has succeeded.
    $config | Add-Member -NotePropertyName nativeHomeIcon -NotePropertyValue $true -Force
    $backup = $settings + '.before-home-icon.' + [DateTime]::UtcNow.ToString('yyyyMMddHHmmssfff') + '.bak'
    $temp = $settings + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $json = $config | ConvertTo-Json -Depth 100
        [IO.File]::WriteAllText($temp, $json, [Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($temp, $settings, $backup)
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
    }
    $marker = Join-Path (Split-Path $settings -Parent) 'home-icon.installed'
    [IO.File]::WriteAllText($marker, '66d55e93e992f9eb', [Text.UTF8Encoding]::new($false))
    Write-Host 'Texture installed; nativeHomeIcon enabled. Start the game and check the phone tile.' 
    Write-Host 'The ViceRPF mod loader must be active in your launcher. If the tile is blank, set nativeHomeIcon to false and report the installation output.'
    exit 0
} catch {
    Write-Host ("Stopped: " + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'If texture installation already succeeded but settings could not be updated, enable nativeHomeIcon manually after checking the output.'
    exit 1
}
