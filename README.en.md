# CustomGameBridgeLauncher

Lenovo 3D Studio's **Game Engine / Game Bridge** (Legion 3D display + eye-tracking camera)
only supports weaving (SBS interlacing) and eye-tracking for a hardcoded list of about 30
games. This project reuses the GameBridge payload Lenovo already installed
(ReShade64.dll + GameBridge.addon + shaders + eye-tracking DLLs) to make the same
weaving + eye-tracking work for **any other game you own that isn't on that list**, via a
standalone launcher.

It does not patch or crack Lenovo's software â€” it copies files that are already installed
into the target game's folder, and cleans them back up when the session ends (a straight
port of Lenovo `GameEngine.exe`'s own `CopyGameFiles`/`RemoveGameFiles` logic).

## Supported scenarios

| Method | Target | Description |
|---|---|---|
| **SuperDepth3D** | Regular 2D games | Lenovo's depth-buffer-based automatic 2Dâ†’3D conversion (`SuperDepth3D.fx`) |
| **Geo-11 / 3DMigoto** | Games that already produce SBS | Applies weaving on top of real stereo rendering made by 3DMigoto (Geo-11) (`GB.fx` trigger) |
| **UEVR + SteamVR + VRto3D** | Unreal games VR-ified with UEVR | UEVR's SBS output goes through the VRto3D virtual HMD ("Headset Window") â†’ weaving applied to `vrcompositor.exe` |

**Method 3 is registered once, not per game.** What gets woven is SteamVR's compositing process
(`vrcompositor.exe`), not the game, so however many UEVR titles you play they all reuse that one
saved entry. To play: **pick that entry in the menu, then launch the game and inject with UEVR
EasyInjector** â€” you don't need to start SteamVR yourself, it comes up automatically. (Prefer
UEVR EasyInjector over driving UEVR directly.)

The key idea: GameBridge only hooks the DXGI swap chain, so it doesn't matter how the
stereo pixels were produced (depth conversion / genuine stereo rendering / VR compositor) -
the same weaving + eye-tracking can be applied either way.

The third scenario applies just the same when a non-UEVR OpenXR app (e.g. desktop2stereo)
drives VRto3D instead - `vrcompositor.exe` doesn't care who opened the OpenXR session.
Confirmed via real testing: on that path (`is3D`/`GB.fx`), Lenovo's `Hotkey.ini` shortcuts
`Ctrl+O` (3D on/off) and `Ctrl+L` (overlay) both work correctly. Previously assumed to be
`SuperDepth3D.fx`-only (reasoning that `GB.fx` has no depth/pop-out parameters for them to
adjust), but these two turn out to be generic `GameEngine.exe`-level toggles. The remaining
depth/pop-out adjustment hotkeys (`KeyDepthIncre`/`KeyPopoutIncre`/etc.) are still unverified
on `GB.fx`, since those are `SuperDepth3D`-parameter-specific.

## Requirements

- **Full support requires 64-bit games** (SuperDepth3D + Geo-11 + VRto3D, both weaving and
  eye-tracking). This is because Lenovo's own payload is 64-bit only.
- **32-bit games get weaving only** (toggle SBS with e.g. `Ctrl+2`), **eye-tracking is not
  supported**. You'll need a 32-bit `srReshade` addon + `ReShade32.dll` you've sourced
  yourself (there's no 32-bit eye-tracking SDK from Lenovo/BOE anywhere, so reverse
  engineering that path was deliberately not pursued).
- Lenovo 3D Studio (including Game Engine) must be installed, and `GameEngine.exe` needs
  to be running (it auto-starts if it's off - the eye-tracking camera was empirically
  confirmed to depend on this process).
- .NET 8 Runtime (not needed for the self-contained release build).
- The Geo-11 method requires 3DMigoto to already be set up in the target game producing an
  SBS picture; the VRto3D method requires SteamVR + the VRto3D driver + UEVR EasyInjector to
  already be installed (prefer EasyInjector over driving UEVR directly).

## Usage

Double-click `Launcher-en.bat` â†’ the `Menu.en.ps1` interactive menu opens.

- Saved entries launch immediately when you pick their number.
- **Playing a UEVR game (method 3)**: pick the saved SteamVR entry â€” it injects, then waits. Then
  **launch the game and inject with UEVR EasyInjector**; SteamVR comes up automatically and
  everything is cleaned up when you quit the game. You never register the game itself.
- **Weaving comes up automatically, on every method.** If it doesn't, toggle it with `Ctrl + O`.
  - **If a particular game crashes on startup** (`DXGI_ERROR_INVALID_CALL` - GameBridge and
    geo-11's `d3d11.dll` hooking the swapchain at the same moment), add `"weaveOffAtStart": true`
    to that entry in `profiles.json`. Only that entry then starts with weaving off, and you press
    `Ctrl + O` once the picture is up.
  - This was seen on a single title, so it is a per-entry exception rather than a global default.
- **A) Add new entry**: pick a conversion method (1/2/3) â†’ select the game's executable
  (file picker) â†’ it only saves once you **visually confirm weaving/eye-tracking actually
  worked on screen (y/n)**, since the exit code alone can't tell us that. If the game is in
  your Steam library, it scans `steamapps\appmanifest_*.acf` locally to find the AppID
  automatically and registers it, so from then on picking the menu number launches it
  directly via that Steam AppID. If it can't find one, it registers in watch mode
  ("inject, then wait for you to launch the game yourself, detect exit, clean up
  automatically").
- **P) Calibration parameter (pupillary distance) [50-80]**: system-global. Includes the
  76-80 range that the tray UI hides (see below).
- **E) Eye-tracking prediction delay [1-99 ms]**: per entry. Affects ghosting that only
  shows up while you move (see below).
- **V) Verify**: checks that the values you set actually reached the service/weaver.
  Delivery only - whether the picture improved is still for your eyes.
- **D) Delete entry**.
- Depth/pop-out values you adjust in-game via the overlay (Ctrl+L) are automatically saved
  back to the profile when the session ends, carrying over to the next launch (SyncBack).
- Everything is stored **inside the launcher folder** - the game list in `profiles.json`,
  per-game tuning in `Profiles\<key>\`. Move the folder and it all comes along.

## Tuning ghosting - P) and E) fix different causes

Tell them apart by **when** the ghosting shows up.

| Symptom | Knob | Range |
|---|---|---|
| Doubled even while holding still | **P)** calibration parameter (pupillary distance) | 50-80 (hard ceiling) |
| Smears only while you move | **E)** prediction delay | 1-99 ms (file-parsing limit) |

### P) Calibration parameter - aligns the images to your eyes

The closer to your actual eye spacing, the sharper it gets. **The maximum is not
automatically best.** It's system-global, so it applies to 3D Media Player and Media
Converter as well as games.

> ⚠️ Pressing `Alt + Numpad(+/-)` makes Lenovo's tray snap the value back into 55-75.
> To keep 76-80, don't use that hotkey - adjust only through `P)`.

### E) Prediction delay - compensates for latency ahead of time

There's a lag between the camera sampling your eye position and that frame reaching the
panel. If your head moved in between, the weave is aligned to **where your eyes were**.
This value says how far ahead to predict, so it does **nothing while you hold still**.

Raising / lowering:

- **Too low** - the weave lags behind your head. Smearing persists the whole time you move
  steadily.
- **Too high** - the weave *leads* your head (overshoot). It assumes you'll keep moving at
  the same speed, so the error is worst exactly when you **stop or change direction**.

```
smears throughout steady motion   = too low   -> raise it
snaps when stopping / reversing   = too high  -> lower it
```

> ⚠️ **Common trap**: panning smoothly back and forth makes even a too-high value look
> good, because overshoot never shows during constant velocity. **Always mix in hard stops
> and direction changes.** And change one value at a time - moving `P)` and `E)` together
> makes it impossible to tell which did what.

**The best value tracks your framerate.** Much of the latency is frame time, which is why
Lenovo gives heavier, lower-framerate titles higher values:

```
45 MonsterHunterRise / 60 Ghostrunner / 65 default / 70 Cyberpunk2077
80 Sekiro,Wukong,Fallout4 / 85 FatalFrame
```

Raising the framerate lowers the optimum and reduces ghosting at the root.

> The raise/lower direction itself is **inference** - from how prediction works plus the
> tuning pattern above. The overshoot end has not been observed directly.

### Why E) is limited to 1-99

`GameBridge.addon` parses `EyePreDelay.ini` only **two digits deep**. Writing `Delay=115`
makes the addon read `11` - silently, with no error anywhere. That's also why every value
Lenovo ships is a two-digit 45-85. So the menu refuses anything over 99.

The unit is milliseconds (`BOE_ETDX_setPredictDelay` divides by `1000.0f`).

### What V) actually verifies

It reads both values back from the far end instead of trusting what was written:

- **Pupillary distance** - `BOE_ET_getPupillaryDistance` queries the service over its named
  pipe (not just reading the file back).
- **Prediction delay** - compares the configured value against what the last session's
  `ReShade.log` recorded the *addon parsing* and the *weaver receiving*. If the weaver never
  initialised, it tells you weaving didn't run that session at all.

**It verifies delivery, not effect.**

## Why the calibration parameter is 50-80 here, not 55-75

Lenovo's tray dialog (`BOE3DServiceTray.exe`) only offers 55-75, but **that limit exists only
in the tray UI.** The actual path the value travels:

```
Tray UI (Nuitka-compiled Python + PySide6)                     55-75  <- UI-only limit
  â”” BOE_ET_setPupillaryDistance (Runtime_BOE_18NBSDK_ETSP.dll)   maxss 50.0f / minss 80.0f
      â”” named pipe \\.\pipe\boe3dservicepipe  ("setPupillary:%f")
          â”” Runtime_Service.exe (BOE3DService, LocalService)      forces 50.0f / 80.0f
              â”” C:\ProgramData\RuntimeService\config.txt          pupillaryvalue=...
                  â”” in-game Runtime_BOE_18NBSDK_ETDX.dll          same 50-80 clamp, then interlaces
```

No `55.0f`/`75.0f` constant exists in any of those four native binaries - the SDK and the
service were built to accept 50-80 all along; only the tray UI narrows it. So the `P)` menu
patches nothing: it calls the already-installed `Runtime_BOE_18NBSDK_ETSP.dll` exactly the way
the tray does (`BOE_ET_initET(logPath, 0, 0)` â†’ `BOE_ET_setPupillaryDistance(value)`). No
administrator rights needed.

- **80 is a hard ceiling.** Passing 90 gets clamped to 80 by the service - confirmed live
  (2026-07-21). Going higher would mean patching the `0x42A00000` (80.0f) constant in
  `Runtime_Service.exe` + `ETSP.dll` + `ETDX.dll`, which breaks code signing and gets reverted
  by Lenovo updates, so we don't.
- The service writes the value straight to `config.txt`, so it survives reboots and game launches.

**Warning - pressing `Alt + Numpad(+/-)` snaps the value back to 75 (confirmed live, 2026-07-21).**
After setting 80, pressing that hotkey immediately overwrote `config.txt` with `75.000000` - not
one step down from 80, but *exactly* 75, because the tray (`BOE3DServiceTray.exe`) clamps to its
own ceiling and rewrites that. It's registered through pynput `GlobalHotKeys`, so it fires
in-game too.

- To keep 76-80, **don't use `Alt + Numpad(+/-)`** - adjust only through the `P)` menu.
  (`GameInjector.Inject` and `--help` still suggest that hotkey for ghosting; that advice holds
  only within the 55-75 range.)
- Lenovo's "Calibration parameter" dialog has a **`Calibration parameter hotkey (Alt + / Alt -)`
  checkbox**. Turning it off should prevent accidental reverts, though this hasn't been verified
  yet. Opening that dialog and confirming may itself reset the value to 75, so re-apply 80 from
  `P)` afterwards.

## Known incompatibilities

Not every 64-bit game works. Confirmed exceptions from actual testing:

- **Diablo IV**: the injected `dxgi.dll` sits in the folder but **never loads at all**
  (`ReShade.log` never gets created, no crash either - it's just silently ignored). Likely
  cause: DX12 + NVIDIA Streamline + its own hardened loader (`diablo_iv_loader.dll`)
  blocking the classic "fake dxgi.dll next to the exe" technique itself. Since it's an
  always-online live-service game with its own anti-cheat (Warden), a more invasive
  workaround wasn't attempted.
- **Steel Rats**: confirmed via a controlled A/B test - launching via Steam AppID with no
  injection works fine, but launching with the injection in place **crashes immediately**
  (`0xc0000005`, inside the game's own module, at the same very-early offset every time).
  Conclusion: the `dxgi.dll` proxy itself fundamentally conflicts with this game's (UE
  4.19.2) initialization.

**General conclusion**: if a game is 64-bit and isn't a special case like Diablo IV where
an anti-cheat/hardened loader specifically blocks the dxgi.dll proxy technique, it should
be supportable via the SuperDepth3D method. Games that already produce SBS output via
Geo-11 (3DMigoto) or VRto3D (UEVR+SteamVR) can also get weaving+eye-tracking via the same
GameBridge injection.

## Code layout

- `LenovoPaths.cs` â€” locates Lenovo's install paths (Game Engine, GameDll, Config, the live
  Hotkey.ini).
- `GameProfile.cs` / `ProfileStore.cs` â€” the profile model and our own config store
  (**`Profiles\<key>\` inside the launcher folder**, so moving the folder takes the settings
  with it. Kept completely separate from Lenovo's `%ProgramData%\Lenovo_3DDir` so Lenovo's own
  background scan thread can't touch it. Profiles left in the old `%LocalAppData%` location are
  migrated automatically on first use).
- `GameInjector.cs` â€” the core inject/cleanup logic, ported from Lenovo
  `GameEngine.Common.UtilityTool.CopyGameFiles`/`RemoveGameFiles`. Includes the 32-bit-only
  path (`InjectFor32Bit`) and `SyncBack`, which pulls depth/pop-out values back at the end
  of a session.
- `GameLauncher.cs` â€” process launch/exit-wait handling (WMI-based, also detects games
  launched via Steam that aren't child processes of ours).
- `GameEngineService.cs` â€” auto-starts `GameEngine.exe` (with a safety wait to avoid racing
  Lenovo's own first-run scan thread).
- `PeArchitecture.cs` â€” 32/64-bit detection via the PE header.
- `ThirdPartyPayload32.cs` â€” paths to the user-supplied 32-bit `ReShade32.dll` + `srReshade`
  addon.
- `Menu.ps1` / `Launcher.bat` (Korean) and `Menu.en.ps1` / `Launcher-en.bat` (English) â€” the
  self-service interactive menu (run entirely by the user, no developer involvement
  needed). `P)` (pupillary distance) and `V)` (verification) P/Invoke Lenovo's SDK straight
  from PowerShell with no `dotnet build`; `E)` (prediction delay) writes the profile's
  `EyePreDelay.ini`.
- `LENOVO_3D_INTERNALS.md` — reverse-engineering notes for the eye-tracking/weaving values
  (call chains, addresses, clamp sites, Lenovo's own per-title tuning, and what was tried
  and reverted).
- `SUPPORTED_GAMES_DEPTH3D.md` â€” a list of 869 games with their own tuning values from the
  [Depth3D](https://github.com/BlueSkyDefender/Depth3D) project (the shader family Lenovo's
  `SuperDepth3D.fx` comes from), plus which of those values reliably map to Lenovo's own
  parameters.

## Build

```
dotnet build
```

`Menu.ps1`/`Menu.en.ps1` look for the executable under `bin\Release\net8.0-selfcontained`
first, then `bin\Release\net8.0`, then `bin\Debug\net8.0`.
