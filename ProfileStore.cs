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
    /// is3D we write our own minimal preset that just enables the GB.fx weave trigger instead.</summary>
    public static string EnsureProfile(string key, bool is3D = false)
    {
        string dir = GetProfileDir(key);
        Directory.CreateDirectory(dir);

        if (is3D)
        {
            string reshadeIni = Path.Combine(dir, "ReShade.ini");
            if (!File.Exists(reshadeIni))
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
            if (!File.Exists(preset))
            {
                File.WriteAllText(preset, """
                    Techniques=GB@GB.fx
                    TechniqueSorting=GB@GB.fx
                    """);
            }
        }
        else
        {
            CopyIfMissing(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShade.ini"), Path.Combine(dir, "ReShade.ini"));
            CopyIfMissing(Path.Combine(LenovoPaths.DefaultConfigDir, "ReShadePreset.ini"), Path.Combine(dir, "ReShadePreset.ini"));
        }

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
