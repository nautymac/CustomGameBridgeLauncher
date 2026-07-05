namespace CustomGameBridgeLauncher;

/// <summary>
/// Lenovo's own GameDll payload is 64-bit only (see PeArchitecture / the Alpha Prime
/// investigation, 2026-07-05). For 32-bit games there is no Lenovo-shipped equivalent, so
/// this points at the 32-bit ReShade core + SR addon the user supplied themselves.
/// Less "official" than LenovoPaths (it's the user's own staging folder, not an installed
/// product path), but it's the only 32-bit-capable payload available on this machine.
/// </summary>
public static class ThirdPartyPayload32
{
    private static readonly string[] CandidateRoots = [@"D:\Geo-11"];

    public static string ReShade32Dll { get; }
    public static string SrReshadeAddon32 { get; }

    static ThirdPartyPayload32()
    {
        string root = CandidateRoots.FirstOrDefault(r =>
            File.Exists(Path.Combine(r, "ReShade32.dll")) && File.Exists(Path.Combine(r, "srReshade_v2.1.0.addon32")))
            ?? CandidateRoots[0];

        ReShade32Dll = Path.Combine(root, "ReShade32.dll");
        SrReshadeAddon32 = Path.Combine(root, "srReshade_v2.1.0.addon32");
    }

    public static bool IsAvailable => File.Exists(ReShade32Dll) && File.Exists(SrReshadeAddon32);
}
