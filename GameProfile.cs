namespace CustomGameBridgeLauncher;

/// <summary>
/// Everything needed to weave+inject-eyetrack an arbitrary game, independent
/// of whether Lenovo's own Game Center hardcodes it into its catalog.
/// </summary>
public sealed class GameProfile
{
    /// <summary>Profile key - also the folder name under our own profile store (mirrors Lenovo's "FileName").</summary>
    public required string Key { get; init; }

    /// <summary>Full path to the target game's exe (used to resolve the game directory and process name).</summary>
    public required string ExePath { get; init; }

    /// <summary>Optional Steam AppID. When set, the game is launched via steam://rungameid/&lt;id&gt; like Lenovo does,
    /// which is important for titles that need the Steam client running (DRM, overlay, achievements).</summary>
    public int? SteamAppId { get; init; }

    /// <summary>Proxy DLL name ReShade64.dll gets renamed to when copied next to the game exe.
    /// "dxgi.dll" covers essentially all DX11/DX12 titles (this is what Lenovo uses for every title
    /// in its own hardcoded catalog). "d3d9.dll" is for old DX9 titles.</summary>
    public string DXName { get; init; } = "dxgi.dll";

    /// <summary>True for games that already render native stereo (e.g. SteamVR titles) and only need
    /// the weave trigger (GB.fx). False (default) for normal monocular games that need the
    /// depth-based SuperDepth3D.fx conversion to SBS.</summary>
    public bool Is3D { get; init; }

    /// <summary>Is3D only, per-profile opt-out: ship the preset with no technique enabled, so
    /// weaving starts OFF and the user turns it on with Ctrl+O once the game is up.
    ///
    /// Weaving is on by default for every method. This exists because one geo-11/3DMigoto title was
    /// seen crashing (DXGI_ERROR_INVALID_CALL) when the weave was already enabled at startup -
    /// GameBridge hooking the swapchain at the same moment geo-11's own d3d11.dll does. That turned
    /// out to be specific to that game rather than to the geo-11 path, so it is opt-in per profile
    /// instead of a blanket default.</summary>
    public bool WeaveOffAtStart { get; init; }

    public string GameDirectory => Path.GetDirectoryName(Path.GetFullPath(ExePath))
        ?? throw new InvalidOperationException($"Could not resolve directory for exe path: {ExePath}");

    public string ExeNameNoExtension => Path.GetFileNameWithoutExtension(ExePath);
}
