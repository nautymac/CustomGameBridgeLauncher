#requires -Version 5.1
# CustomGameBridgeLauncher interactive menu.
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
    Write-Host "[.NET 8 Runtime] 없거나 손상된 것 같습니다 - winget으로 설치를 시도합니다..." -ForegroundColor Yellow
    try {
        winget install Microsoft.DotNet.Runtime.8 --silent --accept-package-agreements --accept-source-agreements | Out-Null
    } catch {
        Write-Host "[.NET 8 Runtime] 자동 설치 실패: $($_.Exception.Message)" -ForegroundColor Red
    }
    return Test-DotNetRuntime
}

function Test-LenovoStudio {
    return (Test-Path 'C:\Program Files\Lenovo\Lenovo 3D Studio\Game Engine') -or
           (Test-Path 'C:\Program Files (x86)\Lenovo\Lenovo 3D Studio\Game Engine')
}

function Get-GameEngineStatusText {
    if (Get-Process -Name 'GameEngine' -ErrorAction SilentlyContinue) {
        return '[GameEngine: 실행 중]'
    }
    return '[GameEngine: 꺼짐 - 실행 시 자동 기동됨]'
}

function Show-Prerequisites {
    $dotnetOk = Install-DotNetRuntimeIfMissing
    $lenovoOk = Test-LenovoStudio

    $dotnetText = if ($dotnetOk) { '[.NET 8: OK]' } else { '[.NET 8: 없음!]' }
    $lenovoText = if ($lenovoOk) { '[Lenovo 3D Studio: OK]' } else { '[Lenovo 3D Studio: 없음!]' }

    Write-Host "$dotnetText $lenovoText $(Get-GameEngineStatusText)"

    if (-not $dotnetOk) {
        Write-Host ".NET 8 Runtime이 없으면 실행 파일이 동작하지 않습니다. https://dotnet.microsoft.com 에서 '.NET Desktop Runtime 8' 을 직접 설치해주세요." -ForegroundColor Red
    }
    if (-not $lenovoOk) {
        Write-Host "Lenovo 3D Studio(Game Engine 포함)가 설치되어 있어야 합니다 - 노트북 제조사 지원 사이트에서 본인 모델용을 설치해주세요." -ForegroundColor Yellow
        $ans = Read-Host "그래도 계속 진행하시겠습니까? (y/n)"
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
    Write-Host "=== $($entry.name) 실행 (mode=$mode) ===" -ForegroundColor Cyan

    # The vrcompositor entry is the one people get lost on: it isn't "a game", it's the SteamVR
    # process that composites every UEVR title, so the launch flow is inverted - we inject and
    # wait, then the user starts the game, and SteamVR comes up on its own.
    if ($entry.exePath -match 'vrcompositor\.exe$') {
        Write-Host ""
        Write-Host "  이 항목은 UEVR 게임 전용 공통 항목입니다 (게임별 등록 불필요)." -ForegroundColor Cyan
        Write-Host "  지금부터 할 일:" -ForegroundColor Cyan
        Write-Host "    1) 게임을 실행하고 UEVR EasyInjector로 주입하세요."
        Write-Host "    2) SteamVR은 따로 켜지 않아도 됩니다 - 주입하면 자동으로 뜹니다."
        Write-Host "    3) 게임을 종료하면 이 창이 알아서 정리하고 끝냅니다."
        Write-Host ""
    }

    if ($entry.is3d) {
        Write-Host ""
        if ($entry.weaveOffAtStart) {
            # Opted out per profile: this entry was hitting a startup crash with the weave already
            # on. Without this note that looks exactly like "the launcher didn't work".
            Write-Host "  ※ 이 항목은 위빙이 꺼진 채로 시작하도록 설정되어 있습니다." -ForegroundColor Yellow
            Write-Host "     화면이 완전히 뜬 다음 Ctrl + O 를 눌러야 3D가 켜집니다." -ForegroundColor Yellow
        } else {
            Write-Host "  ※ 위빙은 자동으로 켜집니다. 안 켜지면 Ctrl + O 로 직접 토글하세요." -ForegroundColor DarkGray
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
    Write-Host "변환 방식을 선택하세요:"
    Write-Host "  1) SuperDepth3D    - 일반 2D 게임, Lenovo 자동 깊이 변환"
    Write-Host "  2) Geo-11/3DMigoto - 이미 SBS 화면을 만드는 게임"
    Write-Host "  3) VRto3D/SteamVR  - UEVR로 VR화된 언리얼 게임"
    Write-Host "                       SteamVR을 한 번만 등록하면 모든 UEVR 게임에 재사용합니다" -ForegroundColor DarkGray
    $method = Read-Host "선택 (1/2/3)"

    if ($method -eq '3') {
        Write-Host ""
        Write-Host "SteamVR/VRto3D 방식은 게임 exe가 아니라 SteamVR 자체의"
        Write-Host "`"vrcompositor.exe`"(실제 스테레오 화면을 합성/출력하는 프로세스)에 적용합니다."
        Write-Host ""
        Write-Host "★ 그래서 이 항목은 게임별로 등록하는 게 아니라 딱 한 번만 등록하면 됩니다." -ForegroundColor Green
        Write-Host "  UEVR로 돌리는 게임이 몇 개든 전부 이 항목 하나를 재사용합니다 -" -ForegroundColor Green
        Write-Host "  위빙이 걸리는 대상이 게임이 아니라 SteamVR의 합성 프로세스이기 때문입니다." -ForegroundColor Green

        $profiles = Get-ProfileList
        $existing = $profiles | Where-Object { $_.mode -eq 'watch' -and $_.exePath -match 'vrcompositor\.exe$' }
        if ($existing) {
            Write-Host ""
            Write-Host "이미 등록되어 있습니다: '$($existing.name)'" -ForegroundColor Yellow
            Write-Host "게임을 추가로 등록할 필요가 없습니다 - UEVR 게임은 전부 이 항목으로 실행하세요." -ForegroundColor Yellow
            Write-Host "(메인 메뉴에서 '$($existing.name)' 번호 선택 -> 게임을 UEVR EasyInjector로 실행)" -ForegroundColor DarkGray
            return
        }

        $detected = Find-VrCompositor
        if ($detected) {
            Write-Host "자동으로 다음 경로를 찾았습니다: $detected"
            $exePath = $detected
        } else {
            Write-Host "자동으로 찾지 못했습니다. SteamVR의 vrcompositor.exe 경로를 직접 입력하세요." -ForegroundColor Yellow
            Write-Host "(보통 ...\steamapps\common\SteamVR\bin\win64\vrcompositor.exe)"
            $exePath = Read-Host "경로"
        }
        if (-not (Test-Path $exePath)) {
            Write-Host "해당 경로에 파일이 없습니다: $exePath" -ForegroundColor Red
            return
        }

        Write-Host ""
        Write-Host "준비물: SteamVR + VRto3D 드라이버 + UEVR EasyInjector."
        Write-Host "steamvr.vrsettings에서 forcedDriver가 vrto3d로 설정되어 있어야 합니다."
        Write-Host ""
        Write-Host "* UEVR 본체를 직접 쓰는 것보다 UEVR EasyInjector 사용을 권장합니다 -" -ForegroundColor DarkGray
        Write-Host "  게임 프로세스를 찾아 붙이는 과정을 알아서 처리해줍니다." -ForegroundColor DarkGray
        Write-Host ""
        Write-Host "등록 후 실제 사용 순서:" -ForegroundColor Cyan
        Write-Host "  1) 메인 메뉴에서 이 항목을 선택 (주입 후 대기 상태가 됩니다)"
        Write-Host "  2) 게임을 실행하고 UEVR EasyInjector로 주입"
        Write-Host "     -> SteamVR은 따로 켤 필요 없이 자동으로 뜹니다"
        Write-Host "  3) 게임을 끝내면 자동으로 정리됩니다"

        $name = Read-Host "표시 이름 (Enter = 'SteamVR (UEVR / VRto3D)')"
        if (-not $name) { $name = 'SteamVR (UEVR / VRto3D)' }
        $key = 'STEAMVR_COMPOSITOR'
        $is3d = $true
        $weaveOffAtStart = $false   # VRto3D attaches to vrcompositor.exe - no geo-11 hook to collide with
        $mode = 'watch'
        $detectedAppId = $null
    }
    elseif ($method -eq '1' -or $method -eq '2') {
        Write-Host ""
        if ($method -eq '2') {
            Write-Host "이 방식은 대상 게임 폴더에 3DMigoto(Geo-11 커뮤니티 빌드)가 미리 설치·설정되어"
            Write-Host "SBS 화면이 나오고 있어야 합니다."
        }
        Write-Host ""
        Write-Host "실제로 게임을 그리는 본체 실행 파일(.exe)을 선택하세요."
        Write-Host "  - 보통 Steam 라이브러리 안 게임 폴더 깊숙이 있습니다"
        Write-Host "    예) ...\steamapps\common\게임명\Binaries\Win64\게임명-Win64-Shipping.exe"
        Write-Host "  - 런처/안티치트용 작은 실행 파일(게임 루트에 있는 것)이 아니라,"
        Write-Host "    실제 그래픽 렌더링이 일어나는 exe여야 위빙이 걸립니다."
        Write-Host "  - 확실치 않으면 작업관리자로 게임을 실행해서 프로세스 이름/경로를 먼저 확인하세요."

        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = "실행 파일 (*.exe)|*.exe"
        $dlg.Title = "게임의 실제 실행 파일을 선택하세요"
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            Write-Host "취소되었습니다." -ForegroundColor Yellow
            return
        }
        $exePath = $dlg.FileName

        $defaultName = [System.IO.Path]::GetFileNameWithoutExtension($exePath)
        $name = Read-Host "표시 이름 (Enter = '$defaultName')"
        if (-not $name) { $name = $defaultName }
        $key = ($defaultName -replace '[^A-Za-z0-9_\-]', '_')
        $is3d = ($method -eq '2')
        # Weaving starts on for every method. A geo-11 title was once seen crashing with it on at
        # startup, but that turned out to be specific to that game rather than the geo-11 path, so
        # it is an opt-out ("weaveOffAtStart" in profiles.json) rather than a default.
        $weaveOffAtStart = $false

        $detectedAppId = Find-SteamAppId $exePath
        if ($detectedAppId) {
            Write-Host "Steam 라이브러리에서 AppID를 자동으로 찾았습니다: $detectedAppId" -ForegroundColor Green
            Write-Host "-> 다음부터는 메뉴에서 번호만 누르면 바로 실행됩니다 (자동 실행 모드)."
            $mode = 'run'
        } else {
            Write-Host "Steam AppID를 찾지 못했습니다 - Steam 게임이 아니거나 라이브러리 위치를 인식하지 못했습니다." -ForegroundColor Yellow
            Write-Host "-> 주입 후 게임을 직접 실행해서 기다리는 방식(watch 모드)으로 등록됩니다."
            $mode = 'watch'
        }
    }
    else {
        Write-Host "잘못된 선택입니다." -ForegroundColor Red
        return
    }

    $entry = [PSCustomObject]@{
        name            = $name
        exePath         = $exePath
        key             = $key
        mode            = $mode
        is3d            = $is3d
        weaveOffAtStart = $weaveOffAtStart
    }
    if ($mode -eq 'run' -and $detectedAppId) {
        $entry | Add-Member -NotePropertyName appid -NotePropertyValue $detectedAppId
    }

    Write-Host ""
    if ($mode -eq 'run') {
        Write-Host "지금 바로 실행합니다 (Steam AppID $detectedAppId 로 자동 실행)..." -ForegroundColor Cyan
    } else {
        Write-Host "지금 바로 실행합니다 (watch 모드: 주입 후 게임을 직접 실행해주세요)..." -ForegroundColor Cyan
    }
    Invoke-Profile $entry | Out-Null

    # Exit code only tells us our tool didn't crash - it can't confirm the weave/eye-tracking
    # was actually visible on screen. Only the person watching the display can confirm that,
    # so ask directly rather than trusting the exit code alone.
    Write-Host ""
    $confirm = Read-Host "실제 화면에서 위빙/아이트래킹이 정상적으로 동작했나요? (y/n)"
    if ($confirm -eq 'y' -or $confirm -eq 'Y') {
        $profiles = @(Get-ProfileList) + $entry
        Set-ProfileList $profiles
        Write-Host "저장했습니다. 다음부터는 메뉴에서 바로 선택할 수 있습니다." -ForegroundColor Green
    } else {
        Write-Host "저장하지 않았습니다 - 설정을 확인하고 다시 추가해주세요." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------------------
# Delete a registered entry
# ---------------------------------------------------------------------------
function Remove-Entry {
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) {
        Write-Host "삭제할 항목이 없습니다." -ForegroundColor Yellow
        return
    }

    Write-Host ""
    Write-Host "삭제할 항목을 선택하세요:"
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1}" -f ($i + 1), $profiles[$i].name)
    }
    Write-Host "  C) 취소"
    $choice = Read-Host "선택"

    if ($choice -eq 'C' -or $choice -eq 'c') { return }

    $idx = 0
    if (-not ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count)) {
        Write-Host "잘못된 선택입니다." -ForegroundColor Yellow
        return
    }

    $target = $profiles[$idx - 1]
    $confirm = Read-Host "'$($target.name)'을(를) 목록에서 삭제하시겠습니까? (y/n)"
    if ($confirm -ne 'y' -and $confirm -ne 'Y') {
        Write-Host "취소되었습니다." -ForegroundColor Yellow
        return
    }

    $remaining = @($profiles | Where-Object { $_ -ne $target })
    Set-ProfileList $remaining
    Write-Host "삭제했습니다: $($target.name)" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Pupillary distance ("교정 매개변수")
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
    if ($null -eq $v) { return '알 수 없음' }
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
        Write-Host "Lenovo 3D Studio의 아이트래킹 SDK를 찾을 수 없습니다." -ForegroundColor Red
        Write-Host "(BOE3DService\src\dll\Runtime_BOE_18NBSDK_ETSP.dll)"
        return
    }

    Write-Host ""
    Write-Host "=== 교정 매개변수(동공거리) 설정 ===" -ForegroundColor Cyan
    Write-Host "현재 값: $(Get-PupillaryValueText)"
    Write-Host ""
    Write-Host "Lenovo 트레이 메뉴의 '교정 매개변수'와 같은 값입니다. 값이 클수록 좌우 분리가"
    Write-Host "커져서 입체감이 강해집니다. Lenovo 트레이 UI는 55~75까지만 허용하지만, 아이트래킹"
    Write-Host "SDK와 서비스는 원래 $PupillaryMin~$PupillaryMax 를 받습니다 - 여기서는 그 전체 범위를 쓸 수 있습니다."
    Write-Host "(Lenovo 파일을 고치는 것이 아니라, 이미 설치된 SDK를 트레이와 똑같이 호출할 뿐입니다.)" -ForegroundColor DarkGray
    Write-Host "$PupillaryMax 를 넘는 값은 서비스가 $PupillaryMax 로 잘라버리므로 입력받지 않습니다." -ForegroundColor DarkGray
    Write-Host ""

    $answer = Read-Host "새 값 ($PupillaryMin-$PupillaryMax, Enter = 취소)"
    if (-not $answer) {
        Write-Host "취소되었습니다." -ForegroundColor Yellow
        return
    }

    $value = 0.0
    if (-not [double]::TryParse($answer, [ref]$value)) {
        Write-Host "숫자를 입력해주세요." -ForegroundColor Yellow
        return
    }
    if ($value -lt $PupillaryMin -or $value -gt $PupillaryMax) {
        Write-Host "$PupillaryMin~$PupillaryMax 범위 안에서 입력해주세요." -ForegroundColor Yellow
        return
    }

    Invoke-SetPupillary $dll $value

    $applied = Get-PupillaryValue
    if ($null -ne $applied -and [Math]::Abs($applied - $value) -lt 0.01) {
        Write-Host "적용되었습니다: $('{0:0.##}' -f $applied)" -ForegroundColor Green
    } elseif ($null -ne $applied) {
        Write-Host "서비스에 실제로 반영된 값: $('{0:0.##}' -f $applied) (요청한 값과 다릅니다)" -ForegroundColor Yellow
    } else {
        Write-Host "적용 결과를 확인하지 못했습니다 ($PupillaryConfig 를 읽을 수 없음)." -ForegroundColor Yellow
    }

    Write-Host "* Lenovo 트레이의 '교정 매개변수' 창을 다시 열거나 Alt + Numpad(+/-) 핫키를 누르면" -ForegroundColor DarkGray
    Write-Host "  트레이가 55~75 범위로 되돌릴 수 있습니다 - 그럴 땐 여기서 다시 설정하세요." -ForegroundColor DarkGray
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
    if ($null -eq $v) { return "미설정 (주입 시 $DefaultEyeDelay ms 적용)" }
    return "$v ms"
}

# Compact form for the main menu list, where a full "미설정 (주입 시 ...)" would drown out the name.
function Get-EyeDelayShort($key) {
    $v = Get-EyeDelay $key
    if ($null -eq $v) { return "${DefaultEyeDelay}ms(기본)" }
    return "${v}ms"
}

# One-line summary for the main menu. The value is per entry, so there may not be a single one -
# say so explicitly rather than printing a bare list of numbers that reads like a range.
# (An entry with no file yet counts as the default, since that's what injection will apply.)
function Get-EyeDelaySummaryText {
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) { return '등록된 항목 없음' }

    $values = foreach ($p in $profiles) {
        $v = Get-EyeDelay $p.key
        if ($null -eq $v) { $DefaultEyeDelay } else { $v }
    }
    $distinct = @($values | Sort-Object -Unique)
    if ($distinct.Count -eq 1) { return "모두 $($distinct[0])ms" }
    return "항목마다 다름 ($($distinct -join ', ')ms)"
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
        Write-Host "등록된 항목이 없습니다. 먼저 A로 게임을 등록해주세요." -ForegroundColor Yellow
        return
    }

    Write-Host ""
    Write-Host "=== 아이트래킹 예측 지연 (EyePreDelay) ===" -ForegroundColor Cyan
    Write-Host "머리를 움직일 때만 생기는 고스팅을 잡는 값입니다(단위: 밀리초). 카메라가 눈 위치를"
    Write-Host "잡은 시점과 그 화면이 패널에 나오는 시점 사이의 지연을 미리 예측해 보정합니다."
    Write-Host "정지 상태의 고스팅에는 영향이 없습니다 - 그건 P) 교정 매개변수 쪽입니다."
    Write-Host ""
    Write-Host "Lenovo는 자기 타이틀마다 45~85로 다르게 튜닝합니다(기본 $DefaultEyeDelay):" -ForegroundColor DarkGray
    Write-Host "  45 MonsterHunterRise / 60 Ghostrunner / 65 기본 / 70 Cyberpunk2077 / 80 Sekiro,Wukong" -ForegroundColor DarkGray
    Write-Host "-> 무겁고 프레임이 낮은(=지연이 큰) 타이틀일수록 값이 높습니다." -ForegroundColor DarkGray
    Write-Host "* 파일이 두 자리까지만 읽히므로 $EyeDelayMin~$EyeDelayMax 만 받습니다 (115를 쓰면 11로 읽힙니다)." -ForegroundColor Yellow
    Write-Host "* 게임 시작 시 한 번만 읽힙니다 - 바꾼 뒤에는 세션을 새로 띄워야 합니다." -ForegroundColor Yellow
    Write-Host ""

    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1,-32} 현재 {2}" -f ($i + 1), $profiles[$i].name, (Get-EyeDelayText $profiles[$i].key))
    }
    Write-Host "  C) 취소"
    $choice = Read-Host "어느 항목을 바꾸시겠습니까?"

    if ($choice -eq 'C' -or $choice -eq 'c') { return }

    $idx = 0
    if (-not ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count)) {
        Write-Host "잘못된 선택입니다." -ForegroundColor Yellow
        return
    }

    $target = $profiles[$idx - 1]
    Write-Host ""
    Write-Host "  항목      : $($target.name)"
    Write-Host "  현재 값   : $(Get-EyeDelayText $target.key)" -ForegroundColor Cyan
    Write-Host "  변경 범위 : $EyeDelayMin ~ $EyeDelayMax ms   (Lenovo 기본 $DefaultEyeDelay ms, 자체 튜닝 범위 45~85 ms)" -ForegroundColor Cyan
    Write-Host ""
    $answer = Read-Host "새 값 ($EyeDelayMin-$EyeDelayMax, R = 기본값 $DefaultEyeDelay 복원, Enter = 취소)"

    if (-not $answer) {
        Write-Host "취소되었습니다." -ForegroundColor Yellow
        return
    }
    if ($answer -eq 'R' -or $answer -eq 'r') {
        Set-EyeDelay $target.key $DefaultEyeDelay
        Write-Host "기본값으로 복원했습니다: $DefaultEyeDelay" -ForegroundColor Green
        return
    }

    $value = 0
    if (-not [int]::TryParse($answer, [ref]$value)) {
        Write-Host "정수를 입력해주세요." -ForegroundColor Yellow
        return
    }
    if ($value -lt $EyeDelayMin -or $value -gt $EyeDelayMax) {
        Write-Host "$EyeDelayMin~$EyeDelayMax 사이로 입력해주세요." -ForegroundColor Yellow
        Write-Host "EyePreDelay.ini는 두 자리까지만 읽히기 때문에, 100 이상을 써도 앞 두 자리로" -ForegroundColor DarkGray
        Write-Host "잘려서 동작합니다(경고 없이)." -ForegroundColor DarkGray
        return
    }

    Set-EyeDelay $target.key $value
    Write-Host "적용했습니다: $value ms  ($(Get-EyeDelayPath $target.key))" -ForegroundColor Green
    Write-Host "다음 실행부터 반영됩니다." -ForegroundColor DarkGray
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
    Write-Host "=== 설정이 실제로 전달됐는지 검증 ===" -ForegroundColor Cyan
    Write-Host "값이 끝단까지 도달했는지만 확인합니다. 화면이 좋아졌는지는 직접 보셔야 합니다." -ForegroundColor DarkGray
    Write-Host ""

    # --- 동공거리 -----------------------------------------------------------
    Write-Host "[1] 교정 매개변수(동공거리)" -ForegroundColor Cyan
    $fromFile = Get-PupillaryValue
    Write-Host "  서비스 파일 : $(if ($null -ne $fromFile) { "$fromFile" } else { '읽을 수 없음' })   ($PupillaryConfig)"
    Write-Host "  SDK 조회 중..." -ForegroundColor DarkGray
    $fromSdk = Get-PupillaryFromSdk
    if ($null -eq $fromSdk) {
        Write-Host "  SDK 응답   : 없음 - BOE3DService가 꺼져 있거나 SDK를 찾지 못했습니다." -ForegroundColor Yellow
    } elseif ($null -ne $fromFile -and [Math]::Abs($fromSdk - $fromFile) -lt 0.01) {
        Write-Host "  SDK 응답   : $('{0:0.##}' -f $fromSdk)" -ForegroundColor Green
        Write-Host "  -> 일치. 서비스까지 정상 전달됨." -ForegroundColor Green
    } else {
        Write-Host "  SDK 응답   : $('{0:0.##}' -f $fromSdk)" -ForegroundColor Yellow
        Write-Host "  -> 파일 값과 다릅니다. 트레이나 Alt+Numpad로 바뀌었을 수 있습니다." -ForegroundColor Yellow
    }
    Write-Host "  * 게임 내 위버가 이 값을 쓰는지는 로그에 안 남아 확인 불가입니다." -ForegroundColor DarkGray
    Write-Host ""

    # --- 예측 지연 ----------------------------------------------------------
    Write-Host "[2] 아이트래킹 예측 지연 (항목별)" -ForegroundColor Cyan
    $profiles = @(Get-ProfileList)
    if ($profiles.Count -eq 0) {
        Write-Host "  등록된 항목이 없습니다." -ForegroundColor Yellow
    }
    foreach ($p in $profiles) {
        $want = Get-EyeDelay $p.key
        if ($null -eq $want) { $want = $DefaultEyeDelay }
        $last = Get-LastSessionDelay $p.key

        Write-Host ("  {0}" -f $p.name)
        Write-Host ("    설정값     : {0} ms" -f $want)
        if ($null -eq $last) {
            Write-Host "    지난 세션  : 기록 없음 - 이 항목을 한 번 실행하면 검증할 수 있습니다." -ForegroundColor DarkGray
            continue
        }
        Write-Host ("    지난 세션  : {0}" -f $last.When)
        if ($null -eq $last.Parsed) {
            Write-Host "    애드온 읽음: (기록 없음)" -ForegroundColor Yellow
        } elseif ($last.Parsed -eq $want) {
            Write-Host ("    애드온 읽음: {0} ms  - 일치" -f $last.Parsed) -ForegroundColor Green
        } else {
            Write-Host ("    애드온 읽음: {0} ms  - 설정값 {1} 과 다릅니다!" -f $last.Parsed, $want) -ForegroundColor Red
            Write-Host "                 (그 세션 이후 값을 바꿨거나, 100 이상이라 잘렸을 수 있습니다)" -ForegroundColor DarkGray
        }
        if ($last.WeaverRan) {
            Write-Host ("    위버 적용  : {0} ms  - 위빙이 실제로 돌았습니다" -f $last.Applied) -ForegroundColor Green
        } else {
            Write-Host "    위버 적용  : 위버가 초기화되지 않았습니다 (그 세션엔 3D가 안 켜짐)" -ForegroundColor Yellow
        }
    }

    Write-Host ""
    Read-Host "계속하려면 Enter를 누르세요"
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
        Write-Host "  처음 실행하시는군요! 간단한 사용법을 안내해 드릴게요." -ForegroundColor Cyan
    } else {
        Write-Host "  도움말" -ForegroundColor Cyan
    }
    Write-Host "======================================================================" -ForegroundColor Cyan

    Write-Host ""
    Write-Host "이 프로그램이 하는 일" -ForegroundColor Cyan
    Write-Host "  Lenovo 3D Studio는 약 30개의 정해진 게임에만 위빙과 아이트래킹을"
    Write-Host "  지원합니다. 이 런처는 같은 기능을 내가 가진 다른 아무 게임에나"
    Write-Host "  적용할 수 있게 해주는 도구입니다."
    Write-Host "  * 32비트 게임은 지원되지 않습니다 (64비트 게임만 가능합니다)." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "위빙 / 아이트래킹이 뭔가요?" -ForegroundColor Cyan
    Write-Host "  - 위빙(Weaving): 노트북의 3D 화면 패널이 왼쪽/오른쪽 눈에 서로 다른"
    Write-Host "    화면을 보여주도록 화면을 짜맞추는 것입니다. 이게 켜져야 입체(3D)로 보입니다."
    Write-Host "  - 아이트래킹(Eye Tracking): 노트북 카메라로 내 눈 위치를 실시간으로"
    Write-Host "    추적해서, 고개를 움직여도 3D가 어긋나지 않게 보정해주는 기능입니다."

    Write-Host ""
    Write-Host "변환 방식 3가지 (A로 새 항목을 추가할 때 고르는 것)" -ForegroundColor Cyan
    Write-Host "  1) SuperDepth3D    - 일반 2D 게임을 Lenovo가 자동으로 깊이를 추정해서"
    Write-Host "                       입체로 바꿔주는 방식. 대부분의 게임은 이걸 고르면 됩니다."
    Write-Host "  2) Geo-11/3DMigoto - 게임이 이미 3DMigoto 같은 도구로 좌우 화면(SBS)을"
    Write-Host "                       직접 만들고 있을 때, 거기에 위빙만 입혀주는 방식."
    Write-Host "  3) VRto3D/SteamVR  - UEVR로 VR처럼 바꾼 언리얼 엔진 게임을 SteamVR +"
    Write-Host "                       VRto3D를 거쳐 3D 화면으로 출력하는 방식. 준비물이 많아"
    Write-Host "                       조금 더 복잡합니다:"
    Write-Host "       - UEVR: 원래 VR을 지원하지 않는 언리얼 엔진 게임에 VR 카메라를 강제로"
    Write-Host "         주입해서, 좌우 눈에 보여줄 스테레오 화면을 만들어내게 해주는 도구."
    Write-Host "       - SteamVR + VRto3D: SteamVR은 원래 그 좌우 화면을 실제 VR 헤드셋으로"
    Write-Host "         보내는 역할을 하는데, VRto3D는 '가짜 헤드셋'인 척 SteamVR을 속여서,"
    Write-Host "         그 화면을 헤드셋 대신 노트북 화면의 별도 창(Headset Window)에 띄웁니다."
    Write-Host "       - 우리 3번 방식: 그 Headset Window를 그리는 프로세스(vrcompositor.exe)에"
    Write-Host "         위빙+아이트래킹을 걸어서, 좌우 화면이 노트북 3D 패널에 정상적인"
    Write-Host "         입체로 보이게 만듭니다."
    Write-Host "       - 최초 준비(한 번만): 1) UEVR EasyInjector로 게임에 VR을 주입해서 좌우"
    Write-Host "         화면이 나오는 것을 먼저 확인 -> 2) SteamVR + VRto3D 드라이버 설치 후"
    Write-Host "         steamvr.vrsettings에서 forcedDriver를 vrto3d로 설정 -> 3) 이 메뉴에서"
    Write-Host "         A) 3번을 골라 vrcompositor.exe를 등록(경로는 자동으로 찾아줍니다)."
    Write-Host "       - ★ 3번은 게임별로 등록하지 않습니다. 딱 한 번만 등록하면 UEVR로 돌리는" -ForegroundColor Green
    Write-Host "         게임 전부가 그 항목 하나를 재사용합니다. 위빙이 걸리는 대상이 게임이" -ForegroundColor Green
    Write-Host "         아니라 SteamVR의 합성 프로세스(vrcompositor.exe)이기 때문입니다." -ForegroundColor Green
    Write-Host "       - 매번 게임할 때: 1) 메뉴에서 등록된 SteamVR 항목을 선택(주입 후 대기)"
    Write-Host "         -> 2) 게임을 실행하고 UEVR EasyInjector로 주입 -> 3) SteamVR은 따로"
    Write-Host "         켤 필요 없이 자동으로 뜹니다 -> 4) 게임 종료하면 자동 정리."
    Write-Host "       - UEVR 본체를 직접 다루는 것보다 UEVR EasyInjector를 권장합니다." -ForegroundColor DarkGray
    Write-Host "  * 어떤 걸 골라야 할지 모르겠으면 우선 1번(SuperDepth3D)을 시도해보세요." -ForegroundColor DarkGray
    Write-Host "  * 3번은 준비물이 많으니, 이미 UEVR로 VR화까지 해둔 게임이 있을 때만 쓰세요." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "메뉴 사용법" -ForegroundColor Cyan
    Write-Host "  - 숫자(1, 2, 3 ...): 이미 등록된 게임을 그 번호로 바로 실행합니다."
    Write-Host "  - A) 새 항목 추가: 새 게임을 등록합니다. 변환 방식을 고르고 게임의"
    Write-Host "    실행 파일을 선택하면, 바로 한 번 실행해서 보여줍니다."
    Write-Host "  - D) 항목 삭제: 등록된 게임을 목록에서 지웁니다."
    Write-Host "  - P) 교정 매개변수(동공거리) 설정: 입체감의 세기를 조절합니다. 값이 클수록"
    Write-Host "    좌우 분리가 커져 입체감이 강해집니다. Lenovo 트레이 메뉴에서는 55~75까지만"
    Write-Host "    고를 수 있지만, 아이트래킹 SDK와 서비스는 원래 $PupillaryMin~$PupillaryMax 를 받으므로"
    Write-Host "    여기서는 그 전체 범위를 쓸 수 있습니다 (Lenovo 파일은 전혀 고치지 않습니다)."
    Write-Host "  - E) 아이트래킹 예측 지연 설정: 항목별로 조절합니다(단위 밀리초, $EyeDelayMin~$EyeDelayMax)."
    Write-Host "    머리를 움직일 때만 생기는 고스팅에 관여합니다(정지 상태는 P) 쪽)."
    Write-Host "    Lenovo도 타이틀마다 45~85로 다르게 씁니다. 기본값은 $DefaultEyeDelay 입니다."
    Write-Host "  - V) 검증: 설정한 값이 실제로 서비스/위버까지 전달됐는지 확인합니다."
    Write-Host "    (전달 여부만 확인합니다. 화면이 좋아졌는지는 직접 보셔야 합니다.)"
    Write-Host "  - H) 도움말: 지금 보고 있는 이 화면을 다시 봅니다."
    Write-Host "  - Q) 종료: 프로그램을 닫습니다."

    Write-Host ""
    Write-Host "고스팅(잔상)이 보일 때 - 어느 값을 만져야 하나" -ForegroundColor Cyan
    Write-Host "  증상이 언제 나타나는지로 구분합니다. 두 값은 서로 다른 원인을 잡습니다."
    Write-Host ""
    Write-Host "  가만히 있어도 겹쳐 보인다      -> P) 교정 매개변수(동공거리)"
    Write-Host "     좌우 화면이 내 눈에 정확히 들어가도록 맞추는 값입니다. 내 실제"
    Write-Host "     눈 간격에 가까울수록 선명해집니다. 최대값이 좋은 게 아닙니다."
    Write-Host ""
    Write-Host "  머리를 움직일 때만 밀리며 겹친다 -> E) 예측 지연"
    Write-Host "     카메라가 눈 위치를 잡은 시점과 그 화면이 실제로 패널에 나오는 시점"
    Write-Host "     사이에는 지연이 있습니다. 그사이 머리가 움직였다면 위빙은 '눈이"
    Write-Host "     있었던 자리'에 맞춰져 있게 됩니다. 이 값은 그만큼 앞을 내다보고"
    Write-Host "     미리 보정하라는 뜻입니다. 정지 상태에는 영향이 없습니다."
    Write-Host ""
    Write-Host "  예측 지연을 올리면 / 내리면 어떻게 되나" -ForegroundColor Cyan
    Write-Host "    너무 낮으면 - 위빙이 머리를 따라오지 못합니다. 천천히 꾸준히 움직이는"
    Write-Host "                  내내 밀린 잔상이 남습니다."
    Write-Host "    너무 높으면 - 위빙이 머리보다 앞서 나갑니다(오버슈트). '이 속도로 계속"
    Write-Host "                  움직일 것'이라고 가정하기 때문에, 멈추거나 방향을 바꾸는"
    Write-Host "                  순간에 가장 심해집니다."
    Write-Host ""
    Write-Host "    -> 그래서 이렇게 구분합니다:" -ForegroundColor Green
    Write-Host "       꾸준히 움직이는 내내 밀린다        = 값이 낮다  -> 올리세요" -ForegroundColor Green
    Write-Host "       멈추거나 방향 바꿀 때 튄다         = 값이 높다  -> 내리세요" -ForegroundColor Green
    Write-Host ""
    Write-Host "    * 흔한 함정: 좌우로 부드럽게만 왕복하며 시험하면 값이 너무 높아도" -ForegroundColor Yellow
    Write-Host "      좋아 보입니다. 등속 구간에서는 오버슈트가 안 드러나기 때문입니다." -ForegroundColor Yellow
    Write-Host "      반드시 급정지와 방향 전환을 섞어서 확인하세요." -ForegroundColor Yellow
    Write-Host "    * 45 / 65 / 85 처럼 간격을 크게 벌려 비교하는 편이 판단하기 쉽습니다." -ForegroundColor DarkGray
    Write-Host "    * 한 번에 한 값씩만 바꾸세요. P)와 E)를 같이 바꾸면 어느 쪽 효과인지" -ForegroundColor DarkGray
    Write-Host "      알 수 없게 됩니다." -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  최적값은 프레임레이트를 따라갑니다" -ForegroundColor Cyan
    Write-Host "    지연의 상당 부분이 프레임 시간입니다. 그래서 Lenovo도 무겁고 프레임이"
    Write-Host "    낮은 게임일수록 높은 값을 씁니다:"
    Write-Host "      45 MonsterHunterRise / 60 Ghostrunner / 65 기본 / 70 Cyberpunk2077"
    Write-Host "      80 Sekiro,Wukong,Fallout4 / 85 FatalFrame"
    Write-Host "    프레임레이트를 올리면 최적값이 내려가고 고스팅도 근본적으로 줄어듭니다."
    Write-Host "    값을 계속 올려야만 나아진다면 지연 자체가 크다는 신호이기도 합니다."

    Write-Host ""
    Write-Host "새 항목을 추가할 때 '실제 화면에서 위빙/아이트래킹이 정상적으로" -ForegroundColor Cyan
    Write-Host "동작했나요? (y/n)'가 뜨는 이유" -ForegroundColor Cyan
    Write-Host "  프로그램이 오류 없이 끝났다고 해서 위빙/아이트래킹이 실제로 화면에"
    Write-Host "  적용됐는지는 알 수 없습니다. 그래서 실행 후 직접 눈으로 화면을 확인하고,"
    Write-Host "  제대로 입체로 보였으면 y, 아니면 n을 입력하세요. y를 눌러야 다음부터"
    Write-Host "  메뉴 목록에 저장되어 번호로 바로 실행할 수 있습니다."

    if ($FirstRun) {
        Write-Host ""
        Write-Host "지금 바로 시작하려면" -ForegroundColor Green
        Write-Host "  아직 등록된 게임이 없습니다. 메인 메뉴에서 A를 눌러 위빙을 적용하고" -ForegroundColor Green
        Write-Host "  싶은 게임의 실행 파일을 선택하세요 (모르겠으면 1번 SuperDepth3D)." -ForegroundColor Green
        Write-Host ""
        Write-Host "이 안내는 저장된 항목이 하나도 없을 때 최초 1회만 자동으로 뜹니다." -ForegroundColor DarkGray
        Write-Host "나중에 다시 보고 싶으면 메인 메뉴에서 H를 누르면 언제든 다시 볼 수 있습니다." -ForegroundColor DarkGray
    }

    Write-Host ""
    Write-Host "======================================================================" -ForegroundColor Cyan
    Read-Host "계속하려면 Enter를 누르세요"
}

# ---------------------------------------------------------------------------
# Main menu loop
# ---------------------------------------------------------------------------
if (-not (Test-Path $LauncherExe)) {
    Write-Host "CustomGameBridgeLauncher.exe를 찾을 수 없습니다: $LauncherExe" -ForegroundColor Red
    Write-Host "먼저 프로젝트를 빌드해주세요 (dotnet build)."
    Read-Host "Enter를 눌러 종료"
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
    Write-Host "참고: 32비트 게임은 지원되지 않습니다." -ForegroundColor DarkGray
    Write-Host ""

    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}) {1,-34} 지연 {2}" -f ($i + 1), $profiles[$i].name, (Get-EyeDelayShort $profiles[$i].key))
    }
    if ($profiles.Count -eq 0) {
        Write-Host "  1) 등록가능" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "  A) 새 항목 추가"
    Write-Host "  D) 항목 삭제"
    Write-Host "  P) 교정 매개변수(동공거리) 설정 [$PupillaryMin-$PupillaryMax] - 현재 $(Get-PupillaryValueText)"
    Write-Host "  E) 아이트래킹 예측 지연 설정 [$EyeDelayMin-$EyeDelayMax ms] - 현재 $(Get-EyeDelaySummaryText)"
    Write-Host "  V) 설정이 실제로 전달됐는지 검증"
    Write-Host "  H) 도움말"
    Write-Host "  Q) 종료"
    Write-Host "======================================================================"

    $choice = Read-Host "선택"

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
            $confirm = Read-Host "게임이 종료됐습니다. 위빙/아이트래킹이 정상적으로 동작했나요? (y/n)"
            if ($confirm -eq 'y' -or $confirm -eq 'Y') {
                Write-Host "완료되었습니다." -ForegroundColor Green
            } else {
                Write-Host "문제가 있었던 것 같습니다. D로 삭제 후 A로 다시 등록해보세요." -ForegroundColor Yellow
            }
        } else {
            Write-Host "잘못된 선택입니다." -ForegroundColor Yellow
        }
    }
}

