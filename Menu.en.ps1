#requires -Version 5.1
# CustomGameBridgeLauncher interactive menu (English).
# Self-contained: move this whole folder anywhere and it keeps working (paths are relative
# to this script, and everything we save - the game list and the per-game profiles - lives inside it).

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$LauncherExe = Join-Path $PSScriptRoot 'bin\Release\net8.0-selfcontained\CustomGameBridgeLauncher.exe'
if (-not (Test-Path $LauncherExe)) {
    $LauncherExe = Join-Path $PSScriptRoot 'bin\Release\net8.0\CustomGameBridgeLauncher.exe'
}
if (-not (Test-Path $LauncherExe)) {
    $LauncherExe = Join-Path $PSScriptRoot 'bin\Debug\net8.0\CustomGameBridgeLauncher.exe'
}
# Everything we store lives inside the launcher folder, so moving that folder takes the game list
# AND every per-game setting with it. (The profile store used to be in %LocalAppData%, which
# stayed behind; CustomGameBridgeLauncher.exe migrates any leftovers there on first use.)
function Get-ProfilesPath {
    Join-Path $PSScriptRoot 'profiles.json'
}

function Get-ProfileStoreDir {
    Join-Path $PSScriptRoot 'Profiles'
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
    # PIPING into ConvertTo-Json enumerates the array, so a single entry comes out as a bare
    # object instead of a one-item array - which is how profiles.json can end up in a different
    # shape depending on how many entries there are. Passing -InputObject keeps the array intact
    # (there is no -AsArray in Windows PowerShell 5.1).
    Set-Content -Path $path -Value (ConvertTo-Json -InputObject @($profiles) -Depth 5) -Encoding UTF8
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
    if ($entry.weaveOffAtStart) { $cliArgs += '--weave-off-at-start' }
    if ($entry.fromLenovo) { $cliArgs += @('--from-lenovo', $entry.fromLenovo) }
    if ($mode -eq 'run' -and $entry.appid) { $cliArgs += @('--appid', [string]$entry.appid) }

    Write-Host ""
    Write-Host "=== Running $($entry.name) (mode=$mode) ===" -ForegroundColor Cyan

    # The vrcompositor entry is the one people get lost on: it isn't "a game", it's the SteamVR
    # process that composites every UEVR title, so the launch flow is inverted - we inject and
    # wait, then the user starts the game, and SteamVR comes up on its own.
    if ($entry.exePath -match 'vrcompositor\.exe$') {
        Write-Host ""
        Write-Host "  This is the shared entry for all UEVR games (no per-game registration)." -ForegroundColor Cyan
        Write-Host "  What to do now:" -ForegroundColor Cyan
        Write-Host "    1) Launch the game and inject with UEVR EasyInjector."
        Write-Host "    2) You don't need to start SteamVR - injecting brings it up automatically."
        Write-Host "    3) Quit the game and this window cleans up and finishes on its own."
        Write-Host ""
    }

    if ($entry.is3d) {
        Write-Host ""
        if ($entry.weaveOffAtStart) {
            # Opted out per profile: this entry was hitting a startup crash with the weave already
            # on. Without this note that looks exactly like "the launcher didn't work".
            Write-Host "  NOTE: this entry is set to start with weaving OFF. Once the picture is up," -ForegroundColor Yellow
            Write-Host "        press Ctrl + O to turn 3D on (press again to turn it off)." -ForegroundColor Yellow
        } else {
            Write-Host "  NOTE: weaving comes up automatically. If it doesn't, toggle it with Ctrl + O." -ForegroundColor DarkGray
        }
        Write-Host ""
    }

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
    Write-Host "                       register SteamVR once, reused by every UEVR game" -ForegroundColor DarkGray
    $method = Read-Host "Choice (1/2/3)"

    if ($method -eq '3') {
        Write-Host ""
        Write-Host "The SteamVR/VRto3D method doesn't target the game's exe - it targets SteamVR's own"
        Write-Host "`"vrcompositor.exe`" (the process that actually composites/outputs the stereo picture)."
        Write-Host ""
        Write-Host "* Which means you register this ONCE, not per game." -ForegroundColor Green
        Write-Host "  However many UEVR titles you play, they all reuse this single entry - what gets" -ForegroundColor Green
        Write-Host "  woven is SteamVR's compositing process, not the game." -ForegroundColor Green

        $profiles = Get-ProfileList
        $existing = $profiles | Where-Object { $_.mode -eq 'watch' -and $_.exePath -match 'vrcompositor\.exe$' }
        if ($existing) {
            Write-Host ""
            Write-Host "Already registered: '$($existing.name)'" -ForegroundColor Yellow
            Write-Host "There's nothing more to add - run every UEVR game through that entry." -ForegroundColor Yellow
            Write-Host "(Pick '$($existing.name)' in the main menu, then launch the game with UEVR EasyInjector)" -ForegroundColor DarkGray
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
        Write-Host "Requires: SteamVR + the VRto3D driver + UEVR EasyInjector, with forcedDriver set"
        Write-Host "to vrto3d in steamvr.vrsettings."
        Write-Host ""
        Write-Host "* Prefer UEVR EasyInjector over driving UEVR itself - it handles finding and" -ForegroundColor DarkGray
        Write-Host "  attaching to the game process for you." -ForegroundColor DarkGray
        Write-Host ""
        Write-Host "How you'll actually use it after registering:" -ForegroundColor Cyan
        Write-Host "  1) Pick this entry in the main menu (it injects, then waits)"
        Write-Host "  2) Launch the game and inject with UEVR EasyInjector"
        Write-Host "     -> you don't need to start SteamVR yourself, it comes up automatically"
        Write-Host "  3) Quit the game and it cleans up on its own"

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
# Pupillary distance ("calibration parameter")
#
# Lenovo's own tray dialog only lets you pick 55-75, but that limit lives purely in the
# tray UI (BOE3DServiceTray.exe). Every layer underneath accepts 50-80: both
# BOE_ET_setPupillaryDistance (maxss 50.0f / minss 80.0f) and Runtime_Service.exe itself
# clamp to that wider range, and no 55/75 constant exists in any of the native binaries.
# So we can reach the 76-80 range the UI hides just by calling Lenovo's already-installed
# SDK the same way the tray does - no patching of any Lenovo file.
#
# The value is owned by the BOE3DService service, which persists it to
# C:\ProgramData\RuntimeService\config.txt (readable by us, writable only by the service),
# so we set it through the SDK and read that file back to confirm what actually took.
# ---------------------------------------------------------------------------
$PupillaryConfig = 'C:\ProgramData\RuntimeService\config.txt'
$PupillaryMin = 50
$PupillaryMax = 80

function Get-PupillaryValue {
    if (-not (Test-Path $PupillaryConfig)) { return $null }
    $raw = Get-Content $PupillaryConfig -Raw -ErrorAction SilentlyContinue
    if ($raw -match 'pupillaryvalue\s*=\s*([0-9.]+)') { return [double]$Matches[1] }
    return $null
}

function Get-PupillaryValueText {
    $v = Get-PupillaryValue
    if ($null -eq $v) { return 'unknown' }
    return ('{0:0.##}' -f $v)
}

function Find-EtspDll {
    foreach ($root in @('C:\Program Files\Lenovo\Lenovo 3D Studio',
                        'C:\Program Files (x86)\Lenovo\Lenovo 3D Studio')) {
        $p = Join-Path $root 'BOE3DService\src\dll\Runtime_BOE_18NBSDK_ETSP.dll'
        if (Test-Path $p) { return $p }
    }
    return $null
}

function Invoke-SetPupillary($dllPath, $value) {
    $dllDir = Split-Path $dllPath -Parent
    $logDir = Get-ProfileStoreDir
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }

    # The SDK prints its own GBK-encoded progress lines straight to the console handle, which
    # can't be silenced in-process (they'd show up as mojibake in this menu). Do the P/Invoke
    # in a child powershell whose stdout we redirect away, then read the result back from the
    # service's config file. (Start-Process -Wait hangs here even after the child exits, so
    # invoke it with the call operator - that also redirects the child's *native* writes.)
    $script = @"
`$ErrorActionPreference = 'SilentlyContinue'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class BoeEt {
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
  public static extern bool SetDllDirectoryW(string path);
  [DllImport("Runtime_BOE_18NBSDK_ETSP.dll", CharSet = CharSet.Ansi)]
  public static extern bool BOE_ET_initET(string logFilePath, int posPredicatDelay, int logLevel);
  [DllImport("Runtime_BOE_18NBSDK_ETSP.dll", CharSet = CharSet.Ansi)]
  public static extern void BOE_ET_setPupillaryDistance(float mm);
}
'@
[void][BoeEt]::SetDllDirectoryW('$dllDir')
[void][BoeEt]::BOE_ET_initET('$logDir', 65, 0)
[BoeEt]::BOE_ET_setPupillaryDistance($value)
Start-Sleep -Milliseconds 300
"@

    $enc = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($script))
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $enc *>&1 | Out-Null
}

function Set-PupillaryDistance {
    $dll = Find-EtspDll
    if (-not $dll) {
        Write-Host "Could not find Lenovo 3D Studio's eye-tracking SDK." -ForegroundColor Red
        Write-Host "(BOE3DService\src\dll\Runtime_BOE_18NBSDK_ETSP.dll)"
        return
    }

    Write-Host ""
    Write-Host "=== Calibration parameter (pupillary distance) ===" -ForegroundColor Cyan
    Write-Host "Current value: $(Get-PupillaryValueText)"
    Write-Host ""
    Write-Host "This is the same value as 'Calibration parameter' in Lenovo's tray menu. Higher"
    Write-Host "values mean wider left/right separation, i.e. a stronger 3D effect. Lenovo's tray"
    Write-Host "UI only allows 55-75, but the eye-tracking SDK and service accept $PupillaryMin-$PupillaryMax - this"
    Write-Host "menu gives you that full range."
    Write-Host "(No Lenovo file is modified - we just call the installed SDK exactly like the tray does.)" -ForegroundColor DarkGray
    Write-Host "Values above $PupillaryMax are rejected here because the service would clamp them to $PupillaryMax anyway." -ForegroundColor DarkGray
    Write-Host ""

    $answer = Read-Host "New value ($PupillaryMin-$PupillaryMax, Enter = cancel)"
    if (-not $answer) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }

    $value = 0.0
    if (-not [double]::TryParse($answer, [ref]$value)) {
        Write-Host "Please enter a number." -ForegroundColor Yellow
        return
    }
    if ($value -lt $PupillaryMin -or $value -gt $PupillaryMax) {
        Write-Host "Please enter a value between $PupillaryMin and $PupillaryMax." -ForegroundColor Yellow
        return
    }

    Invoke-SetPupillary $dll $value

    $applied = Get-PupillaryValue
    if ($null -ne $applied -and [Math]::Abs($applied - $value) -lt 0.01) {
        Write-Host "Applied: $('{0:0.##}' -f $applied)" -ForegroundColor Green
    } elseif ($null -ne $applied) {
        Write-Host "Value actually stored by the service: $('{0:0.##}' -f $applied) (differs from what you asked for)" -ForegroundColor Yellow
    } else {
        Write-Host "Could not confirm the result (cannot read $PupillaryConfig)." -ForegroundColor Yellow
    }

    Write-Host "* Reopening Lenovo's 'Calibration parameter' dialog or pressing the Alt + Numpad(+/-)" -ForegroundColor DarkGray
    Write-Host "  hotkeys may snap the value back into the tray's 55-75 range - just set it again here." -ForegroundColor DarkGray
}

# ---------------------------------------------------------------------------
# Eye-tracking prediction delay (EyePreDelay.ini)
#
# GameBridge.addon reads EyePreDelay.ini once when the target starts and passes the value as the
# second argument of BOE_ETDX_initSDK(logFilePath, posPredicatDelay). The SDK divides it by 1000,
# so the unit is MILLISECONDS: it predicts your eye position that far ahead to compensate for the
# lag between the camera sampling it and the frame reaching the panel. That only matters while you
# MOVE - it does nothing for ghosting you see while holding still (that one is P).
#
# Applies to every method, not just is3D: GameInjector copies EyePreDelay.ini for all 64-bit
# targets, and Lenovo's own per-title values (45-85, all SuperDepth3D games) come from here.
#
# HARD LIMIT - the file is only parsed TWO DIGITS deep. Writing 115 makes the addon read 11, with
# no warning anywhere (confirmed against ReShade.log, 2026-07-22). Hence 1-99 only.
# ---------------------------------------------------------------------------
$DefaultEyeDelay = 65
$EyeDelayMin = 1
$EyeDelayMax = 99

function Get-EyeDelayPath($key) {
    Join-Path (Get-ProfileStoreDir) "$key\EyePreDelay.ini"
}

function Get-EyeDelay($key) {
    $path = Get-EyeDelayPath $key
    if (-not (Test-Path $path)) { return $null }
    $raw = Get-Content $path -Raw -ErrorAction SilentlyContinue
    if ($raw -match 'Delay\s*=\s*([0-9]+)') { return [int]$Matches[1] }
    return $null
}

function Get-EyeDelayText($key) {
    $v = Get-EyeDelay $key
    if ($null -eq $v) { return "unset ($DefaultEyeDelay ms applied on inject)" }
    return "$v ms"
}

# Compact form for the main menu list, where a full "unset (... applied on inject)" would drown
# out the name.
function Get-EyeDelayShort($key) {
    $v = Get-EyeDelay $key
    if ($null -eq $v) { return "${DefaultEyeDelay}ms(default)" }
    return "${v}ms"
}

# One-line summary for the main menu. The value is per entry, so there may not be a single one -
# say so explicitly rather than printing a bare list of numbers that reads like a range.
# (An entry with no file yet counts as the default, since that's what injection will apply.)
function Get-EyeDelaySummaryText {
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) { return 'no entries' }

    $values = foreach ($p in $profiles) {
        $v = Get-EyeDelay $p.key
        if ($null -eq $v) { $DefaultEyeDelay } else { $v }
    }
    $distinct = @($values | Sort-Object -Unique)
    if ($distinct.Count -eq 1) { return "all $($distinct[0])ms" }
    return "varies per entry ($($distinct -join ', ')ms)"
}

function Set-EyeDelay($key, [int]$value) {
    $path = Get-EyeDelayPath $key
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    # Keep whatever trailing fields the file had - their meaning is unknown and Lenovo isn't even
    # consistent about how many there are (ACOdyssey ships "Delay=65,0,0", not ",1,0,0").
    $tail = ',1,0,0'
    if (Test-Path $path) {
        $raw = Get-Content $path -Raw -ErrorAction SilentlyContinue
        if ($raw -match 'Delay\s*=\s*[0-9]+((?:\s*,\s*[0-9]+)*)') { $tail = $Matches[1] }
    }
    Set-Content -Path $path -Value "Delay=$value$tail" -Encoding ASCII
}

function Set-EyePreDelay {
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) {
        Write-Host "No entries registered yet. Add a game with A first." -ForegroundColor Yellow
        return
    }

    Write-Host ""
    Write-Host "=== Eye-tracking prediction delay (EyePreDelay) ===" -ForegroundColor Cyan
    Write-Host "Targets ghosting that only shows up while you MOVE your head (unit: milliseconds)."
    Write-Host "It predicts ahead to cover the lag between the camera sampling your eye position and"
    Write-Host "that frame reaching the panel. It does nothing for ghosting while you hold still -"
    Write-Host "that one is the P) calibration parameter."
    Write-Host ""
    Write-Host "Lenovo tunes this per title across 45-85 (default $DefaultEyeDelay):" -ForegroundColor DarkGray
    Write-Host "  45 MonsterHunterRise / 60 Ghostrunner / 65 Default / 70 Cyberpunk2077 / 80 Sekiro,Wukong" -ForegroundColor DarkGray
    Write-Host "-> heavier, lower-framerate (= higher latency) titles get higher values." -ForegroundColor DarkGray
    Write-Host "* The file is only parsed two digits deep, so $EyeDelayMin-$EyeDelayMax only (115 would be read as 11)." -ForegroundColor Yellow
    Write-Host "* Read once at game startup - relaunch the session after changing it." -ForegroundColor Yellow
    Write-Host ""

    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1,-32} now {2}" -f ($i + 1), $profiles[$i].name, (Get-EyeDelayText $profiles[$i].key))
    }
    Write-Host "  C) Cancel"
    $choice = Read-Host "Which entry?"

    if ($choice -eq 'C' -or $choice -eq 'c') { return }

    $idx = 0
    if (-not ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count)) {
        Write-Host "Invalid choice." -ForegroundColor Yellow
        return
    }

    $target = $profiles[$idx - 1]
    Write-Host ""
    Write-Host "  Entry   : $($target.name)"
    Write-Host "  Current : $(Get-EyeDelayText $target.key)" -ForegroundColor Cyan
    Write-Host "  Range   : $EyeDelayMin - $EyeDelayMax ms   (Lenovo default $DefaultEyeDelay ms, its own tuning spans 45-85 ms)" -ForegroundColor Cyan
    Write-Host ""
    $answer = Read-Host "New value ($EyeDelayMin-$EyeDelayMax, R = restore default $DefaultEyeDelay, Enter = cancel)"

    if (-not $answer) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        return
    }
    if ($answer -eq 'R' -or $answer -eq 'r') {
        Set-EyeDelay $target.key $DefaultEyeDelay
        Write-Host "Restored default: $DefaultEyeDelay" -ForegroundColor Green
        return
    }

    $value = 0
    if (-not [int]::TryParse($answer, [ref]$value)) {
        Write-Host "Please enter a whole number." -ForegroundColor Yellow
        return
    }
    if ($value -lt $EyeDelayMin -or $value -gt $EyeDelayMax) {
        Write-Host "Please enter a value between $EyeDelayMin and $EyeDelayMax." -ForegroundColor Yellow
        Write-Host "EyePreDelay.ini is only parsed two digits deep, so anything over 99 silently runs" -ForegroundColor DarkGray
        Write-Host "as its first two digits." -ForegroundColor DarkGray
        return
    }

    Set-EyeDelay $target.key $value
    Write-Host "Applied: $value ms  ($(Get-EyeDelayPath $target.key))" -ForegroundColor Green
    Write-Host "Takes effect from the next launch." -ForegroundColor DarkGray
}

# ---------------------------------------------------------------------------
# Verification
#
# Both settings are easy to get wrong silently - EyePreDelay.ini is only parsed two digits deep,
# and the pupillary distance is clamped to 50-80 by a service we don't control. So rather than
# trusting what we wrote, read the values back from the far end of each path:
#
#   pupillary : BOE_ET_getPupillaryDistance asks the service over its named pipe and returns what
#               the service actually holds - a step past just reading config.txt.
#   delay     : ReShade.log records both the value the addon parsed out of the file
#               ("HotKeyManager Delay n") and the value handed to the weaver
#               ("init_weaver ... Delay:n"), and GameInjector keeps a copy of the last session's
#               log in the profile folder.
#
# This verifies DELIVERY, not effect - whether the picture actually improved is still your eyes.
# ---------------------------------------------------------------------------
function Get-PupillaryFromSdk {
    $dll = Find-EtspDll
    if (-not $dll) { return $null }
    $dllDir = Split-Path $dll -Parent
    $logDir = Get-ProfileStoreDir
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
    $out = [System.IO.Path]::GetTempFileName()

    # Same child-process trick as Invoke-SetPupillary: the SDK writes GBK progress lines straight
    # to the console handle, so run it out-of-process and hand the answer back through a file.
    $script = @"
`$ErrorActionPreference = 'SilentlyContinue'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class BoeEtGet {
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
  public static extern bool SetDllDirectoryW(string path);
  [DllImport("Runtime_BOE_18NBSDK_ETSP.dll", CharSet = CharSet.Ansi)]
  public static extern bool BOE_ET_initET(string logFilePath, int posPredicatDelay, int logLevel);
  [DllImport("Runtime_BOE_18NBSDK_ETSP.dll")]
  public static extern bool BOE_ET_getPupillaryDistance(out float value);
}
'@
[void][BoeEtGet]::SetDllDirectoryW('$dllDir')
[void][BoeEtGet]::BOE_ET_initET('$logDir', 65, 0)
`$v = [float]0
if ([BoeEtGet]::BOE_ET_getPupillaryDistance([ref]`$v)) { Set-Content -Path '$out' -Value `$v -Encoding ASCII }
"@
    $enc = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($script))
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $enc *>&1 | Out-Null

    $result = $null
    if (Test-Path $out) {
        $raw = (Get-Content $out -Raw).Trim()
        $d = 0.0
        if ($raw -and [double]::TryParse($raw, [ref]$d)) { $result = $d }
    }
    Remove-Item $out -Force -ErrorAction SilentlyContinue
    return $result
}

# What the last session actually ran with, straight out of the preserved ReShade.log.
function Get-LastSessionDelay($key) {
    $log = Join-Path (Get-ProfileStoreDir) "$key\LastSession.ReShade.log"
    if (-not (Test-Path $log)) { return $null }

    $parsed = $null; $applied = $null
    $m = Select-String -Path $log -Pattern 'HotKeyManager Delay (\d+)' | Select-Object -Last 1
    if ($m) { $parsed = [int]$m.Matches[0].Groups[1].Value }
    $m = Select-String -Path $log -Pattern 'init_weaver.*Delay:(\d+)' | Select-Object -Last 1
    if ($m) { $applied = [int]$m.Matches[0].Groups[1].Value }

    return [PSCustomObject]@{
        Parsed    = $parsed                       # value the addon read out of EyePreDelay.ini
        Applied   = $applied                      # value handed to the weaver (null = weave never ran)
        WeaverRan = ($null -ne $applied)
        When      = (Get-Item $log).LastWriteTime
    }
}

function Show-Verification {
    Write-Host ""
    Write-Host "=== Verify the settings actually got through ===" -ForegroundColor Cyan
    Write-Host "This only checks delivery. Whether the picture improved is still for your eyes." -ForegroundColor DarkGray
    Write-Host ""

    Write-Host "[1] Calibration parameter (pupillary distance)" -ForegroundColor Cyan
    $fromFile = Get-PupillaryValue
    Write-Host "  Service file : $(if ($null -ne $fromFile) { "$fromFile" } else { 'unreadable' })   ($PupillaryConfig)"
    Write-Host "  Querying the SDK..." -ForegroundColor DarkGray
    $fromSdk = Get-PupillaryFromSdk
    if ($null -eq $fromSdk) {
        Write-Host "  SDK reply    : none - BOE3DService may be stopped, or the SDK wasn't found." -ForegroundColor Yellow
    } elseif ($null -ne $fromFile -and [Math]::Abs($fromSdk - $fromFile) -lt 0.01) {
        Write-Host "  SDK reply    : $('{0:0.##}' -f $fromSdk)" -ForegroundColor Green
        Write-Host "  -> Match. Delivered to the service correctly." -ForegroundColor Green
    } else {
        Write-Host "  SDK reply    : $('{0:0.##}' -f $fromSdk)" -ForegroundColor Yellow
        Write-Host "  -> Differs from the file. The tray or Alt+Numpad may have changed it." -ForegroundColor Yellow
    }
    Write-Host "  * Whether the in-game weaver uses this value isn't logged anywhere, so it can't be checked." -ForegroundColor DarkGray
    Write-Host ""

    Write-Host "[2] Eye-tracking prediction delay (per entry)" -ForegroundColor Cyan
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) {
        Write-Host "  No entries registered." -ForegroundColor Yellow
    }
    foreach ($p in $profiles) {
        $want = Get-EyeDelay $p.key
        if ($null -eq $want) { $want = $DefaultEyeDelay }
        $last = Get-LastSessionDelay $p.key

        Write-Host ("  {0}" -f $p.name)
        Write-Host ("    Configured  : {0} ms" -f $want)
        if ($null -eq $last) {
            Write-Host "    Last session: no record yet - run this entry once to verify it." -ForegroundColor DarkGray
            continue
        }
        Write-Host ("    Last session: {0}" -f $last.When)
        if ($null -eq $last.Parsed) {
            Write-Host "    Addon read  : (not recorded)" -ForegroundColor Yellow
        } elseif ($last.Parsed -eq $want) {
            Write-Host ("    Addon read  : {0} ms  - match" -f $last.Parsed) -ForegroundColor Green
        } else {
            Write-Host ("    Addon read  : {0} ms  - differs from the configured {1}!" -f $last.Parsed, $want) -ForegroundColor Red
            Write-Host "                  (changed since that session, or truncated because it was 100+)" -ForegroundColor DarkGray
        }
        if ($last.WeaverRan) {
            Write-Host ("    Weaver got  : {0} ms  - weaving actually ran" -f $last.Applied) -ForegroundColor Green
        } else {
            Write-Host "    Weaver got  : never initialised (3D wasn't on during that session)" -ForegroundColor Yellow
        }
    }

    Write-Host ""
    Read-Host "Press Enter to continue"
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
    Write-Host "       - One-time setup: 1) Inject VR into the game with UEVR EasyInjector and"
    Write-Host "         confirm the stereo picture appears -> 2) Install SteamVR + the VRto3D"
    Write-Host "         driver, and set forcedDriver to vrto3d in steamvr.vrsettings -> 3) Pick"
    Write-Host "         A) option 3 in this menu to register vrcompositor.exe (path is found"
    Write-Host "         automatically)."
    Write-Host "       - * Option 3 is registered ONCE, not per game. However many UEVR titles" -ForegroundColor Green
    Write-Host "         you play, they all reuse that single entry - what gets woven is SteamVR's" -ForegroundColor Green
    Write-Host "         compositing process (vrcompositor.exe), not the game." -ForegroundColor Green
    Write-Host "       - Every time you play: 1) Pick the saved SteamVR entry (injects, then waits)"
    Write-Host "         -> 2) Launch the game and inject with UEVR EasyInjector -> 3) SteamVR comes"
    Write-Host "         up automatically, no need to start it yourself -> 4) Quit the game and it"
    Write-Host "         cleans up automatically."
    Write-Host "       - Prefer UEVR EasyInjector over driving UEVR itself." -ForegroundColor DarkGray
    Write-Host "  * If you're not sure which to pick, start with option 1 (SuperDepth3D)." -ForegroundColor DarkGray
    Write-Host "  * Option 3 needs a lot of setup - only use it if you already have a game" -ForegroundColor DarkGray
    Write-Host "    VR-ified with UEVR." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "Menu controls" -ForegroundColor Cyan
    Write-Host "  - Number (1, 2, 3 ...): launch an already-registered game directly by its number."
    Write-Host "  - A) Add new entry: register a new game. Pick a conversion method and select"
    Write-Host "    the game's executable, and it runs once immediately so you can check it."
    Write-Host "  - D) Delete entry: removes a registered game from the list."
    Write-Host "  - P) Calibration parameter (pupillary distance): controls how strong the 3D effect"
    Write-Host "    is - higher values widen the left/right separation. Lenovo's tray menu only offers"
    Write-Host "    55-75, but the eye-tracking SDK and service accept $PupillaryMin-$PupillaryMax, so this menu gives"
    Write-Host "    you the full range (no Lenovo file is modified)."
    Write-Host "  - E) Eye-tracking prediction delay: per-entry, in milliseconds ($EyeDelayMin-$EyeDelayMax). Affects"
    Write-Host "    ghosting that only appears while you MOVE your head (still-image ghosting is P)."
    Write-Host "    Lenovo tunes it per title across 45-85; the default is $DefaultEyeDelay."
    Write-Host "  - V) Verify: checks that the values you set actually reached the service/weaver."
    Write-Host "    (Delivery only - whether the picture improved is still for your eyes.)"
    Write-Host "  - H) Help: shows this screen again."
    Write-Host "  - Q) Quit: closes the program."

    Write-Host ""
    Write-Host "Seeing ghosting - which value do you touch?" -ForegroundColor Cyan
    Write-Host "  Tell them apart by WHEN it shows up. They fix different causes."
    Write-Host ""
    Write-Host "  Doubled even while holding still   -> P) calibration parameter (pupillary distance)"
    Write-Host "     Aligns the left/right images to your eyes. The closer to your actual eye"
    Write-Host "     spacing, the sharper it gets - the maximum is not automatically best."
    Write-Host ""
    Write-Host "  Only smears while you move        -> E) prediction delay"
    Write-Host "     There is a lag between the camera sampling your eye position and that frame"
    Write-Host "     reaching the panel. If your head moved in between, the weave is aligned to"
    Write-Host "     where your eyes WERE. This value says how far ahead to predict. It does"
    Write-Host "     nothing while you hold still."
    Write-Host ""
    Write-Host "  What raising / lowering the prediction delay does" -ForegroundColor Cyan
    Write-Host "    Too low  - the weave lags behind your head. Smearing persists the whole time"
    Write-Host "               you move steadily."
    Write-Host "    Too high - the weave leads your head (overshoot). It assumes you will keep"
    Write-Host "               moving at the same speed, so the error is worst exactly when you"
    Write-Host "               stop or change direction."
    Write-Host ""
    Write-Host "    -> So you can tell them apart:" -ForegroundColor Green
    Write-Host "       smears throughout steady motion   = too low   -> raise it" -ForegroundColor Green
    Write-Host "       snaps when stopping / reversing   = too high  -> lower it" -ForegroundColor Green
    Write-Host ""
    Write-Host "    * Common trap: panning smoothly back and forth makes even a too-high value" -ForegroundColor Yellow
    Write-Host "      look good, because overshoot doesn't show during constant velocity." -ForegroundColor Yellow
    Write-Host "      Always mix in hard stops and direction changes." -ForegroundColor Yellow
    Write-Host "    * Compare widely spaced values (45 / 65 / 85) - easier to judge." -ForegroundColor DarkGray
    Write-Host "    * Change one value at a time. Moving P) and E) together makes it impossible" -ForegroundColor DarkGray
    Write-Host "      to tell which one did what." -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  The best value tracks your framerate" -ForegroundColor Cyan
    Write-Host "    Much of the latency is frame time, which is why Lenovo gives heavier,"
    Write-Host "    lower-framerate titles higher values:"
    Write-Host "      45 MonsterHunterRise / 60 Ghostrunner / 65 default / 70 Cyberpunk2077"
    Write-Host "      80 Sekiro,Wukong,Fallout4 / 85 FatalFrame"
    Write-Host "    Raising the framerate lowers the best value and reduces ghosting at the root."
    Write-Host "    Needing ever-higher values is itself a sign the latency is large."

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
        Write-Host ("  {0}) {1,-34} delay {2}" -f ($i + 1), $profiles[$i].name, (Get-EyeDelayShort $profiles[$i].key))
    }
    if ($profiles.Count -eq 0) {
        Write-Host "  1) available to register" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "  A) Add new entry"
    Write-Host "  D) Delete entry"
    Write-Host "  P) Calibration parameter (pupillary distance) [$PupillaryMin-$PupillaryMax] - now $(Get-PupillaryValueText)"
    Write-Host "  E) Eye-tracking prediction delay [$EyeDelayMin-$EyeDelayMax ms] - now $(Get-EyeDelaySummaryText)"
    Write-Host "  V) Verify the settings actually got through"
    Write-Host "  H) Help"
    Write-Host "  Q) Quit"
    Write-Host "======================================================================"

    $choice = Read-Host "Choice"

    if ($choice -eq 'Q' -or $choice -eq 'q') { break }
    elseif ($choice -eq 'A' -or $choice -eq 'a') { Add-NewEntry }
    elseif ($choice -eq 'D' -or $choice -eq 'd') { Remove-Entry }
    elseif ($choice -eq 'P' -or $choice -eq 'p') { Set-PupillaryDistance }
    elseif ($choice -eq 'E' -or $choice -eq 'e') { Set-EyePreDelay }
    elseif ($choice -eq 'V' -or $choice -eq 'v') { Show-Verification }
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
