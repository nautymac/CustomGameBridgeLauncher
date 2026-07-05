using System.Diagnostics;
using System.Management;

namespace CustomGameBridgeLauncher;

/// <summary>
/// Ports GameListVM.StartGameProcess / GameProcessEnd: launch the game (via Steam if an
/// AppID is known, otherwise directly), wait for it to exit, then hand back control so
/// the caller can remove the injected files.
///
/// Uses WMI process-stop watching like Lenovo does, because Steam-launched games are not
/// child processes of us (Steam spawns them), so Process.WaitForExit() on a directly
/// started process only works for the non-Steam path.
/// </summary>
public static class GameLauncher
{
    public static void RunAndWait(GameProfile profile)
    {
        string processName = profile.ExeNameNoExtension;

        using var exitWatch = StartExitWatch(processName);

        var psi = new ProcessStartInfo { WorkingDirectory = profile.GameDirectory };
        if (profile.SteamAppId is int appId)
        {
            psi.FileName = $"steam://rungameid/{appId}";
            psi.UseShellExecute = true;
        }
        else
        {
            psi.FileName = profile.ExePath;
            psi.UseShellExecute = true;
        }

        Console.WriteLine($"[launch] {psi.FileName} (cwd: {psi.WorkingDirectory})");
        Process.Start(psi);

        // Give the game a moment to actually appear before we start waiting for it to disappear.
        WaitUntilRunning(processName, TimeSpan.FromSeconds(60));

        Console.WriteLine($"[launch] waiting for \"{processName}\" to exit...");
        WaitForExitWithDebounce(processName, exitWatch.Exited);
    }

    /// <summary>
    /// For targets we can't Process.Start ourselves (vrcompositor.exe, which SteamVR spawns;
    /// or any game the user launches by hand via their own Steam library click) - inject has
    /// already happened by the time this is called, so here we just wait for the target to
    /// appear (however long the user takes to start it themselves), then wait for it to exit,
    /// mirroring RunAndWait's exit-wait/debounce behavior for the launch-it-ourselves case.
    /// </summary>
    public static void WatchExternalSession(string processName)
    {
        using var exitWatch = StartExitWatch(processName);

        Console.WriteLine($"[watch] waiting for \"{processName}\" to start (launch it yourself now)...");
        while (Process.GetProcessesByName(processName).Length == 0)
            Thread.Sleep(1000);

        Console.WriteLine($"[watch] \"{processName}\" is running; waiting for it to exit...");
        WaitForExitWithDebounce(processName, exitWatch.Exited);
    }

    private static ExitWatch StartExitWatch(string processName)
    {
        var watcher = new ManagementEventWatcher(
            new WqlEventQuery("SELECT * FROM __InstanceDeletionEvent WITHIN 1 WHERE TargetInstance ISA 'Win32_Process'"));

        var exited = new ManualResetEventSlim(false);
        watcher.EventArrived += (_, e) =>
        {
            var target = (ManagementBaseObject)e.NewEvent["TargetInstance"];
            string? name = target["Name"] as string;
            if (string.Equals(name, processName + ".exe", StringComparison.OrdinalIgnoreCase))
                exited.Set();
        };
        watcher.Start();
        return new ExitWatch(watcher, exited);
    }

    private static void WaitForExitWithDebounce(string processName, ManualResetEventSlim exited)
    {
        exited.Wait();

        // Debounce: some titles (Steam/anticheat wrappers) briefly relaunch under the same name.
        for (int i = 0; i < 5; i++)
        {
            Thread.Sleep(1000);
            if (Process.GetProcessesByName(processName).Length > 0)
            {
                Console.WriteLine("[launch] process restarted, continuing to wait...");
                WaitForFullExit(processName);
                break;
            }
        }
    }

    private static void WaitUntilRunning(string processName, TimeSpan timeout)
    {
        var sw = Stopwatch.StartNew();
        while (sw.Elapsed < timeout)
        {
            if (Process.GetProcessesByName(processName).Length > 0) return;
            Thread.Sleep(500);
        }
        Console.Error.WriteLine($"[warn] \"{processName}\" did not appear to start within {timeout.TotalSeconds}s; " +
                                 "continuing anyway (it may be launching via Steam's own wrapper).");
    }

    private static void WaitForFullExit(string processName)
    {
        while (Process.GetProcessesByName(processName).Length > 0)
            Thread.Sleep(1000);
    }

    private sealed class ExitWatch(ManagementEventWatcher watcher, ManualResetEventSlim exited) : IDisposable
    {
        public ManualResetEventSlim Exited => exited;
        public void Dispose()
        {
            watcher.Dispose();
            exited.Dispose();
        }
    }
}
