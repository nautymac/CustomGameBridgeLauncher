using CustomGameBridgeLauncher;

if (args.Length == 0 || args[0] is "-h" or "--help" or "help")
{
    PrintUsage();
    return 0;
}

try
{
    switch (args[0])
    {
        case "list-lenovo-templates":
            foreach (string dir in Directory.GetDirectories(LenovoPaths.ConfigDir))
                Console.WriteLine(Path.GetFileName(dir));
            return 0;

        case "run":
            return RunCommand(args[1..]);

        case "inject":
            return InjectCommand(args[1..]);

        case "remove":
            return RemoveCommand(args[1..]);

        case "watch":
            return WatchCommand(args[1..]);

        default:
            Console.Error.WriteLine($"Unknown command: {args[0]}");
            PrintUsage();
            return 1;
    }
}
catch (Exception ex)
{
    Console.Error.WriteLine($"[error] {ex.Message}");
    return 1;
}

static int RunCommand(string[] args)
{
    var (profile, fromLenovo) = BuildProfile(args, out bool ok);
    if (!ok) return 1;

    string profileDir = ResolveProfileDir(profile, fromLenovo);

    GameEngineService.EnsureRunning();

    Console.WriteLine("[inject] copying GameBridge payload into game directory...");
    GameInjector.Inject(profile, profileDir);

    try
    {
        GameLauncher.RunAndWait(profile);
    }
    finally
    {
        Console.WriteLine("[sync] saving any in-game depth/popout/eye-separation adjustments back to the profile...");
        GameInjector.SyncBack(profile, profileDir);
        Console.WriteLine("[cleanup] removing injected files from game directory...");
        GameInjector.Remove(profile);
    }

    Console.WriteLine("[done]");
    return 0;
}

static int InjectCommand(string[] args)
{
    // For targets we don't launch ourselves (e.g. vrcompositor.exe, which SteamVR itself
    // spawns) - place the payload now, launch the real thing (SteamVR/the game/UEVR) by
    // hand, then call `remove` yourself once you're done with that session.
    var (profile, fromLenovo) = BuildProfile(args, out bool ok);
    if (!ok) return 1;

    string profileDir = ResolveProfileDir(profile, fromLenovo);
    GameEngineService.EnsureRunning();

    Console.WriteLine("[inject] copying GameBridge payload into target directory...");
    GameInjector.Inject(profile, profileDir);
    Console.WriteLine("[done] now launch the target yourself; run `remove` with the same --exe/--key when finished.");
    return 0;
}

static int RemoveCommand(string[] args)
{
    var (profile, fromLenovo) = BuildProfile(args, out bool ok);
    if (!ok) return 1;

    string profileDir = ResolveProfileDir(profile, fromLenovo);
    Console.WriteLine("[sync] saving any in-game depth/popout/eye-separation adjustments back to the profile...");
    GameInjector.SyncBack(profile, profileDir);
    Console.WriteLine("[cleanup] removing injected files from target directory...");
    GameInjector.Remove(profile);
    Console.WriteLine("[done]");
    return 0;
}

static int WatchCommand(string[] args)
{
    // One-shot version of inject + (wait for you to start it by hand) + remove: for
    // vrcompositor.exe (SteamVR launches it) and for any game the user starts themselves
    // via their own Steam library click instead of an AppID we'd launch for them.
    var (profile, fromLenovo) = BuildProfile(args, out bool ok);
    if (!ok) return 1;

    string profileDir = ResolveProfileDir(profile, fromLenovo);
    GameEngineService.EnsureRunning();

    Console.WriteLine("[inject] copying GameBridge payload into target directory...");
    GameInjector.Inject(profile, profileDir);

    try
    {
        GameLauncher.WatchExternalSession(profile.ExeNameNoExtension);
    }
    finally
    {
        Console.WriteLine("[sync] saving any in-game depth/popout/eye-separation adjustments back to the profile...");
        GameInjector.SyncBack(profile, profileDir);
        Console.WriteLine("[cleanup] removing injected files from target directory...");
        GameInjector.Remove(profile);
    }

    Console.WriteLine("[done]");
    return 0;
}

static (GameProfile profile, string? fromLenovo) BuildProfile(string[] args, out bool ok)
{
    string? exe = null, key = null, fromLenovo = null;
    int? appId = null;
    bool is3d = false, dx9 = false, weaveOffAtStart = false;

    for (int i = 0; i < args.Length; i++)
    {
        switch (args[i])
        {
            case "--exe": exe = args[++i]; break;
            case "--key": key = args[++i]; break;
            case "--appid": appId = int.Parse(args[++i]); break;
            case "--from-lenovo": fromLenovo = args[++i]; break;
            case "--is3d": is3d = true; break;
            case "--weave-off-at-start": weaveOffAtStart = true; break;
            case "--dx9": dx9 = true; break;
            default:
                Console.Error.WriteLine($"Unknown option: {args[i]}");
                ok = false;
                return (null!, null);
        }
    }

    if (exe is null)
    {
        Console.Error.WriteLine("--exe <path> is required.");
        ok = false;
        return (null!, null);
    }
    if (!File.Exists(exe))
    {
        Console.Error.WriteLine($"Exe not found: {exe}");
        ok = false;
        return (null!, null);
    }
    bool is64Bit = PeArchitecture.Is64Bit(exe);
    if (!is64Bit && !ThirdPartyPayload32.IsAvailable)
    {
        Console.Error.WriteLine(
            $"'{exe}' is a 32-bit executable. Lenovo's own GameBridge payload is 64-bit only, " +
            $"and no 32-bit fallback payload was found at '{ThirdPartyPayload32.ReShade32Dll}' / " +
            $"'{ThirdPartyPayload32.SrReshadeAddon32}'. Provide those to weave a 32-bit game.");
        ok = false;
        return (null!, null);
    }

    key ??= Path.GetFileNameWithoutExtension(exe).ToUpperInvariant();

    var profile = new GameProfile
    {
        Key = key,
        ExePath = Path.GetFullPath(exe),
        SteamAppId = appId,
        DXName = dx9 ? "d3d9.dll" : "dxgi.dll",
        Is3D = is3d,
        WeaveOffAtStart = weaveOffAtStart,
    };

    Console.WriteLine($"Lenovo Game Engine dir: {LenovoPaths.GameEngineDir}");
    Console.WriteLine($"Profile key:            {profile.Key}");
    Console.WriteLine($"Game directory:         {profile.GameDirectory}");
    Console.WriteLine($"Architecture:           {(is64Bit ? "x64 (Lenovo GameBridge payload)" : "x86 (32-bit srReshade payload - eye-tracking not available)")}");
    Console.WriteLine($"Proxy DLL:              {profile.DXName}");
    Console.WriteLine($"Is3D:                   {profile.Is3D}");
    if (profile.Is3D)
        Console.WriteLine($"Weave at startup:       {(profile.WeaveOffAtStart ? "OFF (press Ctrl+O in-game to enable)" : "ON (automatic)")}");

    ok = true;
    return (profile, fromLenovo);
}

static string ResolveProfileDir(GameProfile profile, string? fromLenovo)
{
    string profileDir = fromLenovo is not null
        ? ProfileStore.EnsureProfileFromLenovoTemplate(profile.Key, fromLenovo)
        : ProfileStore.EnsureProfile(profile.Key, profile.Is3D, profile.WeaveOffAtStart);
    Console.WriteLine($"Profile config dir:     {profileDir}");
    return profileDir;
}

static void PrintUsage()
{
    Console.WriteLine("""
        CustomGameBridgeLauncher - weave + eye-tracking for arbitrary games,
        independent of Lenovo 3D Studio's hardcoded Game Center catalog.
        Reuses the already-installed Lenovo GameBridge payload (ReShade64.dll,
        GameBridge.addon, shaders, eye-tracking DLLs) read-only.

        Usage:
          CustomGameBridgeLauncher run    --exe <path-to-game.exe> [options]
          CustomGameBridgeLauncher watch  --exe <path-to-target.exe> [options]
          CustomGameBridgeLauncher inject --exe <path-to-target.exe> [options]
          CustomGameBridgeLauncher remove --exe <path-to-target.exe> [--key <name>]

        `run` injects, launches (directly or via Steam AppID), waits for exit, then
        cleans up automatically.

        `watch` injects, then waits for YOU to start the target yourself (SteamVR spawning
        vrcompositor.exe, or you clicking a game in your own Steam library), then waits for
        it to exit and cleans up automatically - no AppID needed since it never launches
        anything itself.

        `inject`/`remove` are the manual two-step version of `watch`, for cases where you
        want to control the cleanup moment yourself instead of blocking on one command.

        In-game tip: Alt + Numpad(+) / Alt + Numpad(-) (numpad keys specifically) adjust
        eye separation - use them if you see ghosting.

        Options:
          --key <name>          Profile key / config folder name (default: exe file name).
          --appid <id>          Steam AppID; launches via steam://rungameid/<id> instead of
                                 the exe directly (recommended for Steam titles). run only.
          --from-lenovo <key>   Seed the profile from one of Lenovo's own hand-tuned
                                 templates (see `list-lenovo-templates`) instead of Default.
          --is3d                Game already renders native stereo (e.g. SteamVR titles);
                                 only registers the weave trigger, skips SuperDepth3D conversion.
                                 Weaving comes up automatically unless --weave-off-at-start.
          --weave-off-at-start  --is3d only, per-title escape hatch: ship the preset with no
                                 technique enabled, so weaving starts OFF and you turn it on with
                                 Ctrl+O once the game is up. Only needed for the odd title that
                                 crashes with the weave already on at startup (one geo-11 game has
                                 been seen doing this); everything else weaves automatically.
          --dx9                 Use the d3d9.dll proxy instead of dxgi.dll (old DX9 titles).

        Other commands:
          list-lenovo-templates  List available Lenovo Config\<key> templates to clone from.

        Example (NieR:Automata, reusing Lenovo's own tuned preset):
          CustomGameBridgeLauncher run --exe "D:\Steam\steamapps\common\NieRAutomata\NieRAutomata.exe" ^
              --key NIER_AUTOMATA --from-lenovo NIER_AUTOMATA --appid 524220
        """);
}
