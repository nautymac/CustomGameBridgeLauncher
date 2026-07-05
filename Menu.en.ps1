#requires -Version 5.1
# CustomGameBridgeLauncher interactive menu (English).
# Self-contained: move this whole folder anywhere and it keeps working (paths are relative
# to this script, and profiles.json's location is tracked via datapath.txt).

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$LauncherExe = Join-Path $PSScriptRoot 'bin\Release\net8.0-selfcontained\CustomGameBridgeLauncher.exe'
if (-not (Test-Path $LauncherExe)) {
    $LauncherExe = Join-Path $PSScriptRoot 'bin\Release\net8.0\CustomGameBridgeLauncher.exe'
}
if (-not (Test-Path $LauncherExe)) {
    $LauncherExe = Join-Path $PSScriptRoot 'bin\Debug\net8.0\CustomGameBridgeLauncher.exe'
}
$DataPathPointer = Join-Path $PSScriptRoot 'datapath.txt'

function Get-DataDir {
    if (Test-Path $DataPathPointer) {
        $p = (Get-Content $DataPathPointer -Raw).Trim()
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $PSScriptRoot
}

function Get-ProfilesPath {
    Join-Path (Get-DataDir) 'profiles.json'
}

function Get-ProfileList {
    $path = Get-ProfilesPath
    if (-not (Test-Path $path)) { return @() }
    $json = Get-Content $path -Raw | ConvertFrom-Json
    if ($null -eq $json) { return @() }
    if ($json -isnot [System.Array]) { return @($json) }
    return $json
}

function Set-ProfileList($profiles) {
    $path = Get-ProfilesPath
    $profiles | ConvertTo-Json -Depth 5 | Set-Content -Path $path -Encoding UTF8
}

# ---------------------------------------------------------------------------
# Prerequisite checks
# ---------------------------------------------------------------------------
function Test-DotNetRuntime {
    # `dotnet` isn't reliably on PATH on every machine (and this exe is a self-contained
    # apphost that doesn't need it), so the real test is just: can the exe itself start?
    if (-not (Test-Path $LauncherExe)) { return $false }
    try {
        $out = & $LauncherExe --help 2>&1
        return $LASTEXITCODE -eq 0
    } catch { return $false }
}

function Install-DotNetRuntimeIfMissing {
    if (Test-DotNetRuntime) { return $true }
    Write-Host "[.NET 8 Runtime] Missing or broken - attempting to install via winget..." -ForegroundColor Yellow
    try {
        winget install Microsoft.DotNet.Runtime.8 --silent --accept-package-agreements --accept-source-agreements | Out-Null
    } catch {
        Write-Host "[.NET 8 Runtime] Automatic install failed: $($_.Exception.Message)" -ForegroundColor Red
    }
    return Test-DotNetRuntime
}

function Test-LenovoStudio {
    return (Test-Path 'C:\Program Files\Lenovo\Lenovo 3D Studio\Game Engine') -or
           (Test-Path 'C:\Program Files (x86)\Lenovo\Lenovo 3D Studio\Game Engine')
}

function Get-GameEngineStatusText {
    if (Get-Process -Name 'GameEngine' -ErrorAction SilentlyContinue) {
        return '[GameEngine: running]'
    }
    return '[GameEngine: off - will auto-start when needed]'
}

function Show-Prerequisites {
    $dotnetOk = Install-DotNetRuntimeIfMissing
    $lenovoOk = Test-LenovoStudio

    $dotnetText = if ($dotnetOk) { '[.NET 8: OK]' } else { '[.NET 8: missing!]' }
    $lenovoText = if ($lenovoOk) { '[Lenovo 3D Studio: OK]' } else { '[Lenovo 3D Studio: missing!]' }

    Write-Host "$dotnetText $lenovoText $(Get-GameEngineStatusText)"

    if (-not $dotnetOk) {
        Write-Host "Without .NET 8 Runtime the executable won't run. Please install '.NET Desktop Runtime 8' from https://dotnet.microsoft.com" -ForegroundColor Red
    }
    if (-not $lenovoOk) {
        Write-Host "Lenovo 3D Studio (including Game Engine) must be installed - get the one for your laptop model from the manufacturer's support site." -ForegroundColor Yellow
        $ans = Read-Host "Continue anyway? (y/n)"
        if ($ans -ne 'y') { exit 1 }
    }
}

# ---------------------------------------------------------------------------
# Running a saved profile
# ---------------------------------------------------------------------------
function Invoke-Profile($entry) {
    $mode = $entry.mode
    if (-not $mode) { $mode = 'run' }

    $cliArgs = @($mode, '--exe', $entry.exePath, '--key', $entry.key)
    if ($entry.is3d) { $cliArgs += '--is3d' }
    if ($entry.fromLenovo) { $cliArgs += @('--from-lenovo', $entry.fromLenovo) }
    if ($mode -eq 'run' -and $entry.appid) { $cliArgs += @('--appid', [string]$entry.appid) }

    Write-Host ""
    Write-Host "=== Running $($entry.name) (mode=$mode) ===" -ForegroundColor Cyan
    & $LauncherExe @cliArgs
    return $LASTEXITCODE
}

# ---------------------------------------------------------------------------
# Add-new flow
# ---------------------------------------------------------------------------
function Find-VrCompositor {
    $candidates = @()
    try {
        $steamPath = [Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Valve\Steam', 'InstallPath', $null)
        if ($steamPath) { $candidates += (Join-Path $steamPath 'steamapps\common\SteamVR\bin\win64\vrcompositor.exe') }
    } catch {}

    foreach ($drive in [System.IO.DriveInfo]::GetDrives()) {
        if (-not $drive.IsReady) { continue }
        $candidates += (Join-Path $drive.RootDirectory.FullName 'Steam\steamapps\common\SteamVR\bin\win64\vrcompositor.exe')
        $candidates += (Join-Path $drive.RootDirectory.FullName 'SteamLibrary\steamapps\common\SteamVR\bin\win64\vrcompositor.exe')
    }

    foreach ($c in $candidates) {
        if (Test-Path $c) { return $c }
    }
    return $null
}

function Find-SteamAppId($exePath) {
    if ($exePath -notmatch '^(?<steamapps>.+\\steamapps)\\common\\(?<installdir>[^\\]+)\\') {
        return $null
    }
    $steamappsDir = $Matches.steamapps
    $installDir = $Matches.installdir

    $manifests = Get-ChildItem -Path $steamappsDir -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue
    foreach ($m in $manifests) {
        $content = Get-Content $m.FullName -Raw -ErrorAction SilentlyContinue
        if ($content -notmatch '"installdir"\s+"([^"]+)"') { continue }
        if ($Matches[1] -ne $installDir) { continue }

        if ($m.Name -match 'appmanifest_(\d+)\.acf') { return [int]$Matches[1] }
        if ($content -match '"appid"\s+"(\d+)"') { return [int]$Matches[1] }
    }
    return $null
}

function Add-NewEntry {
    Write-Host ""
    Write-Host "Choose a conversion method:"
    Write-Host "  1) SuperDepth3D    - regular 2D game, Lenovo's automatic depth conversion"
    Write-Host "  2) Geo-11/3DMigoto - game already produces an SBS (side-by-side) picture"
    Write-Host "  3) VRto3D/SteamVR  - Unreal Engine game VR-ified via UEVR"
    $method = Read-Host "Choice (1/2/3)"

    if ($method -eq '3') {
        Write-Host ""
        Write-Host "The SteamVR/VRto3D method doesn't target the game's exe - it targets SteamVR's own"
        Write-Host "`"vrcompositor.exe`" (the process that actually composites/outputs the stereo picture)."

        $profiles = Get-ProfileList
        $existing = $profiles | Where-Object { $_.mode -eq 'watch' -and $_.exePath -match 'vrcompositor\.exe$' }
        if ($existing) {
            Write-Host "A SteamVR entry is already registered: '$($existing.name)'. Use that one." -ForegroundColor Yellow
            return
        }

        $detected = Find-VrCompositor
        if ($detected) {
            Write-Host "Found this path automatically: $detected"
            $exePath = $detected
        } else {
            Write-Host "Couldn't find it automatically. Enter SteamVR's vrcompositor.exe path yourself." -ForegroundColor Yellow
            Write-Host "(Usually ...\steamapps\common\SteamVR\bin\win64\vrcompositor.exe)"
            $exePath = Read-Host "Path"
        }
        if (-not (Test-Path $exePath)) {
            Write-Host "No file found at that path: $exePath" -ForegroundColor Red
            return
        }

        Write-Host ""
        Write-Host "This method requires SteamVR, the VRto3D driver, and UEVR (or UEVRDeluxe) to already be"
        Write-Host "installed, with forcedDriver set to vrto3d in steamvr.vrsettings."

        $name = Read-Host "Display name (Enter = 'SteamVR (UEVR / VRto3D)')"
        if (-not $name) { $name = 'SteamVR (UEVR / VRto3D)' }
        $key = 'STEAMVR_COMPOSITOR'
        $is3d = $true
        $mode = 'watch'
        $detectedAppId = $null
    }
    elseif ($method -eq '1' -or $method -eq '2') {
        Write-Host ""
        if ($method -eq '2') {
            Write-Host "This method requires 3DMigoto (the Geo-11 community build) to already be installed and"
            Write-Host "configured in the target game's folder, producing an SBS picture."
        }
        Write-Host ""
        Write-Host "Select the actual executable that renders the game (.exe)."
        Write-Host "  - It's usually deep inside the game folder in your Steam library"
        Write-Host "    e.g. ...\steamapps\common\GameName\Binaries\Win64\GameName-Win64-Shipping.exe"
        Write-Host "  - Not the small launcher/anti-cheat executable sitting in the game's root folder -"
        Write-Host "    it needs to be the exe that actually does the graphics rendering for weaving to apply."
        Write-Host "  - If you're not sure, launch the game and check its process name/path in Task Manager first."

        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = "Executable files (*.exe)|*.exe"
        $dlg.Title = "Select the game's actual executable"
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            Write-Host "Cancelled." -ForegroundColor Yellow
            return
        }
        $exePath = $dlg.FileName

        $defaultName = [System.IO.Path]::GetFileNameWithoutExtension($exePath)
        $name = Read-Host "Display name (Enter = '$defaultName')"
        if (-not $name) { $name = $defaultName }
        $key = ($defaultName -replace '[^A-Za-z0-9_\-]', '_')
        $is3d = ($method -eq '2')

        $detectedAppId = Find-SteamAppId $exePath
        if ($detectedAppId) {
            Write-Host "Found the Steam AppID automatically: $detectedAppId" -ForegroundColor Green
            Write-Host "-> From now on, just pick the number in the menu to launch it directly (auto-launch mode)."
            $mode = 'run'
        } else {
            Write-Host "Couldn't find a Steam AppID - it's not a Steam game, or the library location wasn't recognized." -ForegroundColor Yellow
            Write-Host "-> Registered in watch mode (inject, then wait for you to launch the game yourself)."
            $mode = 'watch'
        }
    }
    else {
        Write-Host "Invalid choice." -ForegroundColor Red
        return
    }

    $entry = [PSCustomObject]@{
        name    = $name
        exePath = $exePath
        key     = $key
        mode    = $mode
        is3d    = $is3d
    }
    if ($mode -eq 'run' -and $detectedAppId) {
        $entry | Add-Member -NotePropertyName appid -NotePropertyValue $detectedAppId
    }

    Write-Host ""
    if ($mode -eq 'run') {
        Write-Host "Launching now (auto-launching via Steam AppID $detectedAppId)..." -ForegroundColor Cyan
    } else {
        Write-Host "Launching now (watch mode: after injecting, please launch the game yourself)..." -ForegroundColor Cyan
    }
    Invoke-Profile $entry | Out-Null

    # Exit code only tells us our tool didn't crash - it can't confirm the weave/eye-tracking
    # was actually visible on screen. Only the person watching the display can confirm that,
    # so ask directly rather than trusting the exit code alone.
    Write-Host ""
    $confirm = Read-Host "Did weaving/eye-tracking actually work on screen? (y/n)"
    if ($confirm -eq 'y' -or $confirm -eq 'Y') {
        $profiles = @(Get-ProfileList) + $entry
        Set-ProfileList $profiles
        Write-Host "Saved. From now on you can pick it directly from the menu." -ForegroundColor Green
    } else {
        Write-Host "Not saved - please check the settings and try adding it again." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------------------
# Delete a registered entry
# ---------------------------------------------------------------------------
function Remove-Entry {
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) {
        Write-Host "There's nothing to delete." -ForegroundColor Yellow
        return
    }

    Write-Host ""
    Write-Host "Choose an entry to delete:"
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1}" -f ($i + 1), $profiles[$i].name)
    }
    Write-Host "  C) Cancel"
    $choice = Read-Host "Choice"

    if ($choice -eq 'C' -or $choice -eq 'c') { return }

    $idx = 0
    if (-not ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count)) {
        Write-Host "Invalid choice." -ForegroundColor Yellow
        return
    }

    $target = $profiles[$idx - 1]
    $confirm = Read-Host "Delete '$($target.name)' from the list? (y/n)"
    if ($confirm -ne 'y' -and $confirm -ne 'Y') {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }

    $remaining = @($profiles | Where-Object { $_ -ne $target })
    Set-ProfileList $remaining
    Write-Host "Deleted: $($target.name)" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Change data folder
# ---------------------------------------------------------------------------
function Move-DataFolder {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Select a new folder to store your settings (profiles.json)"
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }
    $newDir = $dlg.SelectedPath
    $oldProfiles = Get-ProfilesPath
    $newProfiles = Join-Path $newDir 'profiles.json'

    if (Test-Path $oldProfiles) {
        Copy-Item $oldProfiles $newProfiles -Force
    }
    Set-Content -Path $DataPathPointer -Value $newDir -Encoding UTF8
    Write-Host "Changed the settings storage location to: $newDir" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Help / tutorial
# ---------------------------------------------------------------------------
function Show-Help {
    param(
        [switch]$FirstRun
    )

    Write-Host ""
    Write-Host "======================================================================" -ForegroundColor Cyan
    if ($FirstRun) {
        Write-Host "  Welcome! Here's a quick rundown of how this works." -ForegroundColor Cyan
    } else {
        Write-Host "  Help" -ForegroundColor Cyan
    }
    Write-Host "======================================================================" -ForegroundColor Cyan

    Write-Host ""
    Write-Host "What this program does" -ForegroundColor Cyan
    Write-Host "  Lenovo 3D Studio only supports weaving and eye-tracking for about 30"
    Write-Host "  hardcoded games. This launcher lets you apply the same features to"
    Write-Host "  any other game you own."
    Write-Host "  * 32-bit games are not supported (64-bit games only)." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "What are weaving and eye-tracking?" -ForegroundColor Cyan
    Write-Host "  - Weaving: interlacing the picture so your laptop's 3D panel shows a"
    Write-Host "    different image to your left and right eye. It has to be on for you to see 3D."
    Write-Host "  - Eye Tracking: the laptop's camera tracks your eye position in real time,"
    Write-Host "    so the 3D stays correctly aligned even when you move your head."

    Write-Host ""
    Write-Host "The 3 conversion methods (chosen when adding a new entry with A)" -ForegroundColor Cyan
    Write-Host "  1) SuperDepth3D    - Lenovo automatically estimates depth for a regular 2D"
    Write-Host "                       game and converts it to stereo. Most games should use this."
    Write-Host "  2) Geo-11/3DMigoto - for games already producing a side-by-side (SBS) picture"
    Write-Host "                       via a tool like 3DMigoto - this just adds weaving on top."
    Write-Host "  3) VRto3D/SteamVR  - for Unreal Engine games VR-ified with UEVR, output through"
    Write-Host "                       SteamVR + VRto3D to the 3D screen. More setup is involved:"
    Write-Host "       - UEVR: injects a VR camera into Unreal Engine games that don't natively"
    Write-Host "         support VR, forcing them to render the stereo (left/right eye) picture."
    Write-Host "       - SteamVR + VRto3D: SteamVR normally sends that stereo picture to a real VR"
    Write-Host "         headset. VRto3D pretends to be a headset (a virtual HMD) to fool SteamVR,"
    Write-Host "         and shows that picture in a window on your laptop screen (the Headset"
    Write-Host "         Window) instead of on an actual headset."
    Write-Host "       - What our method 3 does: applies weaving+eye-tracking to the process that"
    Write-Host "         draws that Headset Window (vrcompositor.exe), so the stereo picture shows"
    Write-Host "         up as proper 3D on your laptop's panel."
    Write-Host "       - Setup order: 1) Inject VR into the game with UEVR (or UEVRDeluxe) and"
    Write-Host "         confirm the stereo picture appears -> 2) Install SteamVR + the VRto3D"
    Write-Host "         driver, and set forcedDriver to vrto3d in steamvr.vrsettings -> 3) Pick"
    Write-Host "         option 3 in this menu once to register vrcompositor.exe (the path is"
    Write-Host "         found automatically) -> 4) From then on, launch the game+UEVR+SteamVR"
    Write-Host "         yourself, then run the saved SteamVR entry from the menu."
    Write-Host "  * If you're not sure which to pick, start with option 1 (SuperDepth3D)." -ForegroundColor DarkGray
    Write-Host "  * Option 3 needs a lot of setup - only use it if you already have a game" -ForegroundColor DarkGray
    Write-Host "    VR-ified with UEVR." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "Menu controls" -ForegroundColor Cyan
    Write-Host "  - Number (1, 2, 3 ...): launch an already-registered game directly by its number."
    Write-Host "  - A) Add new entry: register a new game. Pick a conversion method and select"
    Write-Host "    the game's executable, and it runs once immediately so you can check it."
    Write-Host "  - D) Delete entry: removes a registered game from the list."
    Write-Host "  - M) Change settings folder: moves the registered list (profiles.json) to another folder."
    Write-Host "  - H) Help: shows this screen again."
    Write-Host "  - Q) Quit: closes the program."

    Write-Host ""
    Write-Host "Why 'Did weaving/eye-tracking actually work on screen? (y/n)' shows up" -ForegroundColor Cyan
    Write-Host "when adding a new entry" -ForegroundColor Cyan
    Write-Host "  The program finishing without an error doesn't tell us whether weaving/eye-tracking"
    Write-Host "  actually showed up on screen. So after running it, check the screen with your own"
    Write-Host "  eyes - if it looked properly 3D, answer y, otherwise n. Only a y answer saves it,"
    Write-Host "  so you can launch it directly by number from then on."

    if ($FirstRun) {
        Write-Host ""
        Write-Host "To get started right now" -ForegroundColor Green
        Write-Host "  You don't have any games registered yet. Press A in the main menu and" -ForegroundColor Green
        Write-Host "  select the executable of the game you want to weave (if unsure, pick 1) SuperDepth3D)." -ForegroundColor Green
        Write-Host ""
        Write-Host "This message only shows automatically once, when there are no registered entries." -ForegroundColor DarkGray
        Write-Host "You can bring it back anytime later by pressing H in the main menu." -ForegroundColor DarkGray
    }

    Write-Host ""
    Write-Host "======================================================================" -ForegroundColor Cyan
    Read-Host "Press Enter to continue"
}

# ---------------------------------------------------------------------------
# Main menu loop
# ---------------------------------------------------------------------------
if (-not (Test-Path $LauncherExe)) {
    Write-Host "Could not find CustomGameBridgeLauncher.exe at: $LauncherExe" -ForegroundColor Red
    Write-Host "Please build the project first (dotnet build)."
    Read-Host "Press Enter to exit"
    exit 1
}

Show-Prerequisites

# First run = profiles.json has never been created (not just "currently empty" -
# Get-ProfileList returns @() in both cases, but Remove-Entry can empty an existing
# file without deleting it, so we check the file itself to avoid re-showing this
# after the user adds then removes their only profile).
if (-not (Test-Path (Get-ProfilesPath))) {
    Show-Help -FirstRun
}

while ($true) {
    $profiles = @(Get-ProfileList)

    Write-Host ""
    Write-Host "============== Lenovo Legion9 3D Game Launcher ==============" -ForegroundColor Cyan
    Write-Host (Get-GameEngineStatusText)
    Write-Host "Note: 32-bit games are not supported." -ForegroundColor DarkGray
    Write-Host ""

    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1}" -f ($i + 1), $profiles[$i].name)
    }
    if ($profiles.Count -eq 0) {
        Write-Host "  1) available to register" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "  A) Add new entry"
    Write-Host "  D) Delete entry"
    Write-Host "  M) Change settings folder"
    Write-Host "  H) Help"
    Write-Host "  Q) Quit"
    Write-Host "======================================================================"

    $choice = Read-Host "Choice"

    if ($choice -eq 'Q' -or $choice -eq 'q') { break }
    elseif ($choice -eq 'A' -or $choice -eq 'a') { Add-NewEntry }
    elseif ($choice -eq 'D' -or $choice -eq 'd') { Remove-Entry }
    elseif ($choice -eq 'M' -or $choice -eq 'm') { Move-DataFolder }
    elseif ($choice -eq 'H' -or $choice -eq 'h') { Show-Help }
    else {
        $idx = 0
        if ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count) {
            Invoke-Profile $profiles[$idx - 1] | Out-Null

            # Exit code alone can't tell us whether the weave/eye-tracking was actually
            # visible on screen (and a nonzero exit code doesn't necessarily mean it failed -
            # WMI-based exit detection can be flaky) - ask directly instead of showing a
            # code that looks scarier than the situation usually is.
            Write-Host ""
            $confirm = Read-Host "The game has exited. Did weaving/eye-tracking work correctly? (y/n)"
            if ($confirm -eq 'y' -or $confirm -eq 'Y') {
                Write-Host "Done." -ForegroundColor Green
            } else {
                Write-Host "Looks like there was a problem. Try deleting it with D and re-adding it with A." -ForegroundColor Yellow
            }
        } else {
            Write-Host "Invalid choice." -ForegroundColor Yellow
        }
    }
}
