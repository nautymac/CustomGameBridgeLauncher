namespace CustomGameBridgeLauncher;

/// <summary>
/// Faithful port of GameEngine.Common.UtilityTool.CopyGameFiles / RemoveGameFiles
/// (decompiled from the installed GameEngine.exe v1.1.0.10), generalized to work
/// for any GameProfile instead of Lenovo's ~30-title hardcoded catalog.
/// </summary>
public static class GameInjector
{
    /// <summary>Files always copied flat into the game directory, regardless of DXName/Is3D.</summary>
    private static readonly string[] WeaveFiles = ["boe_ET_Predict.dll", "Runtime_BOE_18NBSDK_ETDX.dll"];

    public static void Inject(GameProfile profile, string profileConfigDir)
    {
        Console.WriteLine("[note] Alt + Numpad(+) / Alt + Numpad(-) adjusts eye separation (interocular distance) " +
                           "in-game - use these (numpad keys specifically, not the top-row +/-) if you see ghosting; " +
                           "the right separation value eliminates it.");

        if (!PeArchitecture.Is64Bit(profile.ExePath))
        {
            InjectFor32Bit(profile, profileConfigDir);
            return;
        }

        string gameDir = profile.GameDirectory;
        var toCopy = new List<string> { RequireFile(LenovoPaths.LiveHotkeyIniPath) };

        // Shader payload: Is3D games only need the empty weave-trigger shader;
        // normal 2D games need SuperDepth3D's depth-based stereo conversion.
        string[] shaderFiles = profile.Is3D
            ? ["GB.fx", "ReShade.fxh", "GameBridge.addon"]
            : ["SuperDepth3D.fx", "ReShade.fxh", "GameBridge.addon"];

        foreach (string name in shaderFiles)
            toCopy.Add(RequireFile(Path.Combine(LenovoPaths.GameDllDir, name)));

        foreach (string name in WeaveFiles)
            toCopy.Add(RequireFile(Path.Combine(LenovoPaths.GameDllDir, "weave", name)));

        foreach (string name in new[] { "ReShade.ini", "ReShadePreset.ini", "EyePreDelay.ini" })
            toCopy.Add(RequireFile(Path.Combine(profileConfigDir, name)));

        string coreDllSource = ResolveCoreDllSource(profile.DXName);
        RequireFile(coreDllSource);

        foreach (string src in toCopy)
        {
            string dest = Path.Combine(gameDir, Path.GetFileName(src));
            ResetReadonly(dest);
            File.Copy(src, dest, overwrite: true);
        }

        string coreDllDest = Path.Combine(gameDir, profile.DXName);
        ResetReadonly(coreDllDest);
        File.Copy(coreDllSource, coreDllDest, overwrite: true);
    }

    /// <summary>
    /// Lenovo's own payload is 64-bit only. For 32-bit games (e.g. Alpha Prime) we instead
    /// use the user-supplied 32-bit ReShade core + the "srReshade" SR addon (a differently
    /// branded but presumably equivalent addon to GameBridge.addon - unconfirmed, first
    /// live attempt). No 32-bit eye-tracking DLLs are available anywhere on this machine,
    /// so eye-tracking is expected NOT to work here yet, only the weave/SBS side.
    /// </summary>
    private static void InjectFor32Bit(GameProfile profile, string profileConfigDir)
    {
        if (!ThirdPartyPayload32.IsAvailable)
            throw new FileNotFoundException(
                $"32-bit target detected but the 32-bit payload isn't available at " +
                $"'{ThirdPartyPayload32.ReShade32Dll}' / '{ThirdPartyPayload32.SrReshadeAddon32}'.");

        string gameDir = profile.GameDirectory;

        string hotkeyDest = Path.Combine(gameDir, "Hotkey.ini");
        ResetReadonly(hotkeyDest);
        File.Copy(RequireFile(LenovoPaths.LiveHotkeyIniPath), hotkeyDest, overwrite: true);

        // srReshade_v2.1.0.addon32 -> needs a plain ".addon" extension for ReShade to auto-load it.
        string addonDest = Path.Combine(gameDir, "srReshade.addon");
        ResetReadonly(addonDest);
        File.Copy(ThirdPartyPayload32.SrReshadeAddon32, addonDest, overwrite: true);

        foreach (string name in new[] { "ReShade.ini", "ReShadePreset.ini", "EyePreDelay.ini" })
        {
            string src = RequireFile(Path.Combine(profileConfigDir, name));
            string dest = Path.Combine(gameDir, name);
            ResetReadonly(dest);
            File.Copy(src, dest, overwrite: true);
        }

        string coreDllDest = Path.Combine(gameDir, profile.DXName);
        ResetReadonly(coreDllDest);
        File.Copy(ThirdPartyPayload32.ReShade32Dll, coreDllDest, overwrite: true);

        // Confirmed against Alpha Prime (2026-07-05): unlike GameBridge.addon, srReshade
        // doesn't enable the weave automatically - it registers Ctrl+<n> hotkeys and starts
        // with SBS off until toggled. toggle_lens_key (Ctrl+2) is the one that turns on SBS.
        Console.WriteLine("[note] 32-bit srReshade path: SBS starts OFF. Press Ctrl+2 in-game to toggle it on " +
                           "(Ctrl+1/3/4/5 toggle sr/3d/lens+3d/latency-mode respectively).");
    }

    /// <summary>
    /// Ports GameListVM.GameProcessEnd -> UtilityTool.SyncGameini: whatever depth/popout/eye
    /// separation the user dialed in during the session (via the ReShade overlay sliders,
    /// since the custom hotkeys don't reliably drive these - only the 3D toggle does) gets
    /// copied back into the profile store before Remove() deletes it from the game folder,
    /// so the adjustment carries over to the next launch instead of resetting to default.
    /// Call this before Remove(), while the files still exist in the game directory.
    /// </summary>
    public static void SyncBack(GameProfile profile, string profileConfigDir)
    {
        string gameDir = profile.GameDirectory;
        foreach (string name in new[] { "ReShade.ini", "ReShadePreset.ini" })
        {
            string src = Path.Combine(gameDir, name);
            if (!File.Exists(src)) continue;
            string dest = Path.Combine(profileConfigDir, name);
            try
            {
                ResetReadonly(dest);
                File.Copy(src, dest, overwrite: true);
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"[warn] could not sync back {name}: {ex.Message}");
            }
        }

        PreserveLog(gameDir, profileConfigDir);
    }

    /// <summary>
    /// ReShade.log is the only record of what GameBridge actually did during a session - which
    /// Delay it got, whether the weaver initialized, what the swapchain looked like. Remove()
    /// deletes it along with everything else we injected, so keep the last session's copy in the
    /// profile folder; otherwise every "it looked wrong on screen" report is undiagnosable after
    /// the fact.
    /// </summary>
    private static void PreserveLog(string gameDir, string profileConfigDir)
    {
        string src = Path.Combine(gameDir, "ReShade.log");
        if (!File.Exists(src)) return;
        try
        {
            string dest = Path.Combine(profileConfigDir, "LastSession.ReShade.log");
            ResetReadonly(dest);
            File.Copy(src, dest, overwrite: true);
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[warn] could not keep a copy of ReShade.log: {ex.Message}");
        }
    }

    public static void Remove(GameProfile profile)
    {
        string gameDir = profile.GameDirectory;
        var names = new List<string>
        {
            "ReShadePreset.ini", "EyePreDelay.ini", "ReShade.ini",
            "ReShade1.ini", "ReShade2.ini", "ReShade3.ini", "ReShade4.ini", "ReShade5.ini",
            "SuperDepth3D.fx", "GB.fx", "ReShade.fxh", "GameBridge.addon", "srReshade.addon", "HotKey.ini",
            "boe_ET_Predict.dll", "Runtime_BOE_18NBSDK_ETDX.dll",
            "ReShade.log", // Lenovo's own RemoveGameFiles forgets this one; we clean it up too.
            profile.DXName,
        };

        foreach (string name in names)
        {
            string path = Path.Combine(gameDir, name);
            if (!File.Exists(path)) continue;
            TryDelete(path);
        }

        // ReShade rotates its log (ReShade.log, ReShade.log1, ReShade.log2, ...) - sweep all of them.
        foreach (string path in Directory.EnumerateFiles(gameDir, "ReShade.log*"))
            TryDelete(path);
    }

    private static void TryDelete(string path)
    {
        try
        {
            ResetReadonly(path);
            File.Delete(path);
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[warn] could not remove {path}: {ex.Message}");
        }
    }

    private static string ResolveCoreDllSource(string dxName) => dxName switch
    {
        "dxgi.dll" => Path.Combine(LenovoPaths.GameDllDir, "ReShade64.dll"),
        "d3d9.dll" => Path.Combine(LenovoPaths.GameDllDir, "dxgi32.dll"),
        _ => throw new NotSupportedException($"Unsupported DXName '{dxName}'. Lenovo's own GameEngine only supports \"dxgi.dll\" or \"d3d9.dll\"."),
    };

    private static string RequireFile(string path)
    {
        if (!File.Exists(path))
            throw new FileNotFoundException($"Required GameBridge payload file is missing: {path}", path);
        return path;
    }

    private static void ResetReadonly(string path)
    {
        if (!File.Exists(path)) return;
        var attrs = File.GetAttributes(path);
        if ((attrs & FileAttributes.ReadOnly) == FileAttributes.ReadOnly)
            File.SetAttributes(path, attrs & ~FileAttributes.ReadOnly);
    }
}
