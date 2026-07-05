using System.Diagnostics;

namespace CustomGameBridgeLauncher;

/// <summary>
/// Empirically confirmed (2026-07-05, tested on Ori and the Will of the Wisps):
/// injecting the GameBridge payload into a game's directory is NOT sufficient by itself.
/// Weave and eye-tracking only activate when Lenovo's own GameEngine.exe process is
/// running in the background at the moment the target game starts - almost certainly
/// because GameEngine.exe is what calls BOESDKHelper.InitializeBOESDK() /
/// BOE_ETDX_initSDK() to bootstrap the BOE eye-tracking SDK session that the
/// GameBridge.addon injected into the game just attaches to as a client.
///
/// This has nothing to do with Game Center's hardcoded catalog - we never touch or
/// need Game Center's UI, we just need the GameEngine.exe *process* alive. So we make
/// sure of that ourselves instead of asking the user to remember to do it.
///
/// IMPORTANT RACE CONDITION: GameEngine.exe's own GameListVM.Initial() spawns a
/// one-time background thread (CheckGameInstalled) that walks its ~30-title hardcoded
/// catalog, resolves each one's real install directory, and - for any title it doesn't
/// itself consider "currently started" - calls the exact same RemoveGameFiles() we use,
/// on that title's REAL game directory. If our target game happens to be one of
/// Lenovo's own cataloged titles (which is common, since we've been validating against
/// exactly those titles) and we inject into it while that one-time sweep is still
/// running, GameEngine can delete the files we just placed there.
/// The sweep only ever runs once per GameEngine.exe process lifetime and is pure local
/// file I/O (fast), so we only need to out-wait it the moment we're the ones starting
/// the process fresh - if it was already running, that sweep completed long ago and
/// injecting immediately is safe.
/// </summary>
public static class GameEngineService
{
    private static readonly TimeSpan StartupSweepSafetyMargin = TimeSpan.FromSeconds(10);

    public static void EnsureRunning()
    {
        if (Process.GetProcessesByName("GameEngine").Length > 0)
        {
            Console.WriteLine("[gameengine] already running - its startup file sweep is long done, safe to inject now.");
            return;
        }

        string exePath = Path.Combine(LenovoPaths.GameEngineDir, "GameEngine.exe");
        Console.WriteLine($"[gameengine] not running, starting it: {exePath}");
        Process.Start(new ProcessStartInfo(exePath) { UseShellExecute = true });

        Console.WriteLine($"[gameengine] waiting {StartupSweepSafetyMargin.TotalSeconds:F0}s for its BOE SDK init " +
                           "AND its one-time CheckGameInstalled file sweep to finish before we inject...");
        Thread.Sleep(StartupSweepSafetyMargin);
    }
}
