#requires -Version 5.1
# CustomGameBridgeLauncher interactive menu.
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
    if ($entry.fromLenovo) { $cliArgs += @('--from-lenovo', $entry.fromLenovo) }
    if ($mode -eq 'run' -and $entry.appid) { $cliArgs += @('--appid', [string]$entry.appid) }

    Write-Host ""
    Write-Host "=== $($entry.name) 실행 (mode=$mode) ===" -ForegroundColor Cyan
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
    $method = Read-Host "선택 (1/2/3)"

    if ($method -eq '3') {
        Write-Host ""
        Write-Host "SteamVR/VRto3D 방식은 게임 exe가 아니라 SteamVR 자체의"
        Write-Host "`"vrcompositor.exe`"(실제 스테레오 화면을 합성/출력하는 프로세스)에 적용합니다."

        $profiles = Get-ProfileList
        $existing = $profiles | Where-Object { $_.mode -eq 'watch' -and $_.exePath -match 'vrcompositor\.exe$' }
        if ($existing) {
            Write-Host "이미 SteamVR 항목이 메뉴에 등록되어 있습니다: '$($existing.name)'. 그 항목을 사용하세요." -ForegroundColor Yellow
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
        Write-Host "이 방식은 SteamVR, VRto3D 드라이버, UEVR(또는 UEVRDeluxe)가 미리 설치되어 있어야 하고,"
        Write-Host "steamvr.vrsettings에서 forcedDriver가 vrto3d로 설정되어 있어야 합니다."

        $name = Read-Host "표시 이름 (Enter = 'SteamVR (UEVR / VRto3D)')"
        if (-not $name) { $name = 'SteamVR (UEVR / VRto3D)' }
        $key = 'STEAMVR_COMPOSITOR'
        $is3d = $true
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
# Change data folder
# ---------------------------------------------------------------------------
function Move-DataFolder {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "설정(profiles.json)을 저장할 새 폴더를 선택하세요"
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-Host "취소되었습니다." -ForegroundColor Yellow
        return
    }
    $newDir = $dlg.SelectedPath
    $oldProfiles = Get-ProfilesPath
    $newProfiles = Join-Path $newDir 'profiles.json'

    if (Test-Path $oldProfiles) {
        Copy-Item $oldProfiles $newProfiles -Force
    }
    Set-Content -Path $DataPathPointer -Value $newDir -Encoding UTF8
    Write-Host "설정 저장 위치를 변경했습니다: $newDir" -ForegroundColor Green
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
    Write-Host "       - 사용 순서: 1) UEVR(또는 UEVRDeluxe)로 게임에 VR을 주입해서 좌우 화면이"
    Write-Host "         나오는 것을 먼저 확인 -> 2) SteamVR + VRto3D 드라이버 설치 후"
    Write-Host "         steamvr.vrsettings에서 forcedDriver를 vrto3d로 설정 -> 3) 이 메뉴에서"
    Write-Host "         3번을 골라 vrcompositor.exe를 한 번 등록(경로는 자동으로 찾아줍니다)"
    Write-Host "         -> 4) 이후엔 게임+UEVR+SteamVR을 직접 실행하고, 등록된 SteamVR 항목을"
    Write-Host "         메뉴에서 실행하면 됩니다."
    Write-Host "  * 어떤 걸 골라야 할지 모르겠으면 우선 1번(SuperDepth3D)을 시도해보세요." -ForegroundColor DarkGray
    Write-Host "  * 3번은 준비물이 많으니, 이미 UEVR로 VR화까지 해둔 게임이 있을 때만 쓰세요." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "메뉴 사용법" -ForegroundColor Cyan
    Write-Host "  - 숫자(1, 2, 3 ...): 이미 등록된 게임을 그 번호로 바로 실행합니다."
    Write-Host "  - A) 새 항목 추가: 새 게임을 등록합니다. 변환 방식을 고르고 게임의"
    Write-Host "    실행 파일을 선택하면, 바로 한 번 실행해서 보여줍니다."
    Write-Host "  - D) 항목 삭제: 등록된 게임을 목록에서 지웁니다."
    Write-Host "  - M) 설정 저장 위치 변경: 등록된 목록(profiles.json)을 다른 폴더로 옮깁니다."
    Write-Host "  - H) 도움말: 지금 보고 있는 이 화면을 다시 봅니다."
    Write-Host "  - Q) 종료: 프로그램을 닫습니다."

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
        Write-Host ("  {0}) {1}" -f ($i + 1), $profiles[$i].name)
    }
    if ($profiles.Count -eq 0) {
        Write-Host "  1) 등록가능" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "  A) 새 항목 추가"
    Write-Host "  D) 항목 삭제"
    Write-Host "  M) 설정 저장 위치 변경"
    Write-Host "  H) 도움말"
    Write-Host "  Q) 종료"
    Write-Host "======================================================================"

    $choice = Read-Host "선택"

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

