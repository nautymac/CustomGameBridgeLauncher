namespace CustomGameBridgeLauncher;

/// <summary>
/// Locates the already-installed Lenovo 3D Studio "Game Engine" payload
/// (ReShade64.dll, GameBridge.addon, shaders, eye-tracking weave DLLs).
/// We only ever read from here - nothing is written back into the Lenovo
/// install directory, so this tool cannot corrupt or conflict with the
/// official Lenovo 3D Studio installation.
/// </summary>
public static class LenovoPaths
{
    private static readonly string[] CandidateRoots =
    [
        @"C:\Program Files\Lenovo\Lenovo 3D Studio\Game Engine",
        @"C:\Program Files (x86)\Lenovo\Lenovo 3D Studio\Game Engine",
    ];

    public static string GameEngineDir { get; }
    public static string GameDllDir { get; }
    public static string ConfigDir { get; }
    public static string DefaultConfigDir { get; }

    /// <summary>The user's live, possibly-customized Hotkey.ini (KeyThreeD/KeyOverlay/KeyDepthIncre/...),
    /// same one GameEngine.exe itself writes to and reads from - falls back to the factory
    /// default shipped in the install directory if the user has never opened Game Center.</summary>
    public static string LiveHotkeyIniPath
    {
        get
        {
            string live = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
                "Lenovo_3DDir", "GameEngine", Environment.UserName, "Hotkey", "Hotkey.ini");
            return File.Exists(live) ? live : Path.Combine(GameEngineDir, "Hotkey", "Hotkey.ini");
        }
    }

    static LenovoPaths()
    {
        GameEngineDir = CandidateRoots.FirstOrDefault(Directory.Exists)
            ?? throw new DirectoryNotFoundException(
                "Could not find the Lenovo 3D Studio \"Game Engine\" install directory. " +
                "Is Lenovo 3D Studio installed? Checked: " + string.Join(", ", CandidateRoots));

        GameDllDir = Path.Combine(GameEngineDir, "GameDll");
        ConfigDir = Path.Combine(GameEngineDir, "Config");
        DefaultConfigDir = Path.Combine(ConfigDir, "Default");

        if (!Directory.Exists(GameDllDir))
            throw new DirectoryNotFoundException($"GameDll payload not found at: {GameDllDir}");
        if (!Directory.Exists(DefaultConfigDir))
            throw new DirectoryNotFoundException($"Default config template not found at: {DefaultConfigDir}");
    }
}
