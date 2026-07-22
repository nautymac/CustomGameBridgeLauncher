namespace CustomGameBridgeLauncher;

/// <summary>
/// Manages our OWN per-game config folders (ReShade.ini / ReShadePreset.ini / EyePreDelay.ini),
/// completely independent from Lenovo's %ProgramData%\Lenovo_3DDir\...\Config tree.
///
/// Kept independent on purpose: Lenovo's GameEngine.exe runs a background thread
/// (GameListVM.CheckGameInstalled) that scans its own hardcoded game list and deletes
/// injected files for anything it doesn't think is "currently started". Staying out of
/// its Config directory means our custom profiles can never be touched by that logic.
/// </summary>
public static class ProfileStore
{
    /// <summary>
    /// Profiles live in a "Profiles" folder next to the launcher itself, so moving the launcher
    /// folder takes every setting with it (this used to be %LocalAppData%, which stayed behind).
    ///
    /// The exe sits several levels down in bin\...\, so walk up looking for the folder that holds
    /// Launcher.bat / Menu.ps1 and treat that as the launcher root. If nothing matches (e.g. a
    /// flattened copy of just the exe), fall back to the exe's own directory.
    /// </summary>
    private static readonly string RootDir = Path.Combine(FindLauncherRoot(), "Profiles");

    private static string FindLauncherRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        for (var d = dir; d is not null; d = d.Parent)
        {
            if (File.Exists(Path.Combine(d.FullName, "Launcher.bat"))
                || File.Exists(Path.Combine(d.FullName, "Menu.ps1")))
                return d.FullName;
        }
        return AppContext.BaseDirectory;
    }

    /// <summary>Old location, kept only so existing settings can be carried over once.</summary>
    private static readonly string LegacyRootDir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "CustomGameBridgeLauncher", "Profiles");

    /// <summary>
    /// One-time move of a profile that still lives in the old %LocalAppData% location. Copies
    /// rather than moves, so the old copy stays as a fallback if anything goes wrong.
    /// </summary>
    private static void MigrateFromLegacy(string key, string dir)
    {
        string legacy = Path.Combine(LegacyRootDir, key);
        if (!Directory.Exists(legacy)) return;

        foreach (string src in Directory.GetFiles(legacy))
        {
            string dest = Path.Combine(dir, Path.GetFileName(src));
            if (File.Exists(dest)) continue;
            try { File.Copy(src, dest); }
            catch (Exception ex) { Console.Error.WriteLine($"[warn] could not migrate {Path.GetFileName(src)}: {ex.Message}"); }
        }
        Console.WriteLine($"[migrate] carried over previous settings for '{key}' from {legacy}");
    }

    public static string GetProfileDir(string key) => Path.Combine(RootDir, key);

    /// <summary>Ensures a profile folder exists, seeding it from Lenovo's own "Default" template
    /// (identical to what Lenovo's own, unused, GameListVM.AddNewGameItem does) the first time.
    ///
    /// When is3D is true (content is already stereo SBS - e.g. produced by the user's own
    /// Geo-11/3DMigoto setup), Lenovo's Default template is the WRONG seed: every preset
    /// Lenovo actually ships (Default, and even the vestigial SteamVR one) points at
    /// Techniques=SuperDepth3D@SuperDepth3D.fx, because GameEngine.exe's Is3D=true/GB.fx code
    /// path exists but is never exercised by anything in its own hardcoded catalog. So for
    /// is3D we write our own minimal preset that just enables the GB.fx weave trigger instead.
    ///
    /// A ".is3d" marker records which mode last populated this profile folder. If a later call
    /// passes a different is3D than what's on record (e.g. a profile first set up with --is3d
    /// gets re-injected without it, or vice versa), ReShade.ini/ReShadePreset.ini are force-
    /// regenerated for the new mode instead of being left as stale leftovers - otherwise the
    /// preset can end up referencing a technique/file (GB@GB.fx or SuperDepth3D@SuperDepth3D.fx)
    /// that GameInjector never actually copied for the mode actually used this run, and weaving
    /// silently never triggers (confirmed live with A Juggler's Tale, 2026-07-18: preset said
    /// GB@GB.fx but only SuperDepth3D.fx was present in the game folder).</summary>
    public static string EnsureProfile(string key, bool is3D = false, bool weaveOffAtStart = false)
    {
        string dir = GetProfileDir(key);
        Directory.CreateDirectory(dir);
        MigrateFromLegacy(key, dir);

        string modeMarkerPath = Path.Combine(dir, ".is3d");
        bool modeChanged = !File.Exists(modeMarkerPath)
            || !bool.TryParse(File.ReadAllText(modeMarkerPath).Trim(), out bool cachedIs3D)
            || cachedIs3D != is3D;

        if (is3D)
        {
            string reshadeIni = Path.Combine(dir, "ReShade.ini");
            if (modeChanged || !File.Exists(reshadeIni))
            {
                File.WriteAllText(reshadeIni, """
                    [GENERAL]
                    EffectSearchPaths=.\**
                    TextureSearchPaths=.\reshade-shaders\Textures
                    PresetPath=.\ReShadePreset.ini
                    PerformanceMode=0
                    """);
            }

            // Weaving comes up automatically (Techniques=GB@GB.fx) unless the profile opts out via
            // WeaveOffAtStart - see GameProfile for the one title that needed that.
            //
            // Both lines are re-asserted every run, leaving all other lines (the saved depth/popout
            // uniforms) untouched. Needed because ReShade's AutoSavePreset rewrites the preset
            // mid-session and SyncBack copies that back here, which has been observed to blank out
            // TechniqueSorting entirely - leaving a preset that names no shader for Ctrl+O to
            // toggle.
            string preset = Path.Combine(dir, "ReShadePreset.ini");
            string wantedTechniques = weaveOffAtStart ? "" : "GB@GB.fx";
            if (modeChanged || !File.Exists(preset))
            {
                File.WriteAllText(preset, $"""
                    Techniques={wantedTechniques}
                    TechniqueSorting=GB@GB.fx
                    """);
            }
            else
            {
                SetPresetLine(preset, "Techniques", wantedTechniques);
                SetPresetLine(preset, "TechniqueSorting", "GB@GB.fx");
            }
        }
        else if (modeChanged)
        {
            // Switching (back) into SuperDepth3D mode - overwrite outright rather than
            // CopyIfMissing, since a stale is3D=true preset must not survive the switch.
            File.Copy(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShade.ini"), Path.Combine(dir, "ReShade.ini"), overwrite: true);
            File.Copy(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShadePreset.ini"), Path.Combine(dir, "ReShadePreset.ini"), overwrite: true);
        }
        else
        {
            CopyIfMissing(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShade.ini"), Path.Combine(dir, "ReShade.ini"));
            CopyIfMissing(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShadePreset.ini"), Path.Combine(dir, "ReShadePreset.ini"));
        }

        File.WriteAllText(modeMarkerPath, is3D.ToString());

        string eyePreDelay = Path.Combine(dir, "EyePreDelay.ini");
        if (!File.Exists(eyePreDelay))
        {
            // Same value Lenovo ships for every one of its own titles (camera-delay calibration).
            File.WriteAllText(eyePreDelay, "Delay=65,1,0,0\n");
        }

        return dir;
    }

    /// <summary>Clone an existing Lenovo-tuned profile (e.g. Config\NIER_AUTOMATA) instead of the generic Default,
    /// when the target game happens to be one Lenovo already hand-tuned SuperDepth3D parameters for.</summary>
    public static string EnsureProfileFromLenovoTemplate(string key, string lenovoTemplateKey)
    {
        string templateDir = Path.Combine(LenovoPaths.ConfigDir, lenovoTemplateKey);
        if (!Directory.Exists(templateDir))
            throw new DirectoryNotFoundException($"No Lenovo template named '{lenovoTemplateKey}' at {templateDir}");

        string dir = GetProfileDir(key);
        Directory.CreateDirectory(dir);
        MigrateFromLegacy(key, dir);

        CopyIfMissing(Path.Combine(templateDir, "ReShade.ini"), Path.Combine(dir, "ReShade.ini"));
        CopyIfMissing(Path.Combine(templateDir, "ReShadePreset.ini"), Path.Combine(dir, "ReShadePreset.ini"));
        CopyIfMissing(Path.Combine(templateDir, "EyePreDelay.ini"), Path.Combine(dir, "EyePreDelay.ini"));

        return dir;
    }

    private static void CopyIfMissing(string source, string dest)
    {
        if (!File.Exists(dest) && File.Exists(source))
            File.Copy(source, dest, overwrite: false);
    }

    /// <summary>Set one "Key=value" line in an existing ReShade preset, leaving every other line -
    /// including the saved depth/popout uniforms - exactly as it was. Used to re-assert the weave
    /// technique and its sorting on each run, since ReShade rewrites the preset mid-session.</summary>
    private static void SetPresetLine(string presetPath, string key, string value)
    {
        var lines = new List<string>(File.ReadAllLines(presetPath));
        int idx = lines.FindIndex(l => l.StartsWith(key + "=", StringComparison.OrdinalIgnoreCase));
        if (idx >= 0)
            lines[idx] = $"{key}={value}";
        else
            lines.Insert(0, $"{key}={value}");
        File.WriteAllText(presetPath, string.Join(Environment.NewLine, lines) + Environment.NewLine);
    }
}
