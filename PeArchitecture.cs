namespace CustomGameBridgeLauncher;

/// <summary>
/// Every file in Lenovo's GameDll payload (ReShade64.dll, GameBridge.addon, the two
/// eye-tracking DLLs) is 64-bit only - there is no 32-bit build shipped anywhere in the
/// installed Lenovo 3D Studio. Injecting them next to a 32-bit game (e.g. Alpha Prime,
/// an old x86 title) doesn't just fail to weave - the game itself typically fails to
/// start at all, because Windows can't load a 64-bit DLL into a 32-bit process. Confirmed
/// against Alpha Prime's AlphaPrime.exe (2026-07-05): this happens silently unless we check first.
/// </summary>
public static class PeArchitecture
{
    public static bool Is64Bit(string exePath)
    {
        using var stream = File.OpenRead(exePath);
        using var reader = new BinaryReader(stream);

        stream.Seek(0x3C, SeekOrigin.Begin);
        int peHeaderOffset = reader.ReadInt32();

        stream.Seek(peHeaderOffset + 4, SeekOrigin.Begin);
        ushort machine = reader.ReadUInt16();

        const ushort IMAGE_FILE_MACHINE_AMD64 = 0x8664;
        return machine == IMAGE_FILE_MACHINE_AMD64;
    }
}
