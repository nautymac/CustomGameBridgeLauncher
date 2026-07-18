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
    private static readonly string RootDir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "CustomGameBridgeLauncher", "Profiles");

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
    public static string EnsureProfile(string key, bool is3D = false)
    {
        string dir = GetProfileDir(key);
        Directory.CreateDirectory(dir);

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
            string preset = Path.Combine(dir, "ReShadePreset.ini");
            if (modeChanged || !File.Exists(preset))
            {
                File.WriteAllText(preset, """
                    Techniques=GB@GB.fx
                    TechniqueSorting=GB@GB.fx
                    """);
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
}
