namespace Triage;

/// Which build this is. The Microsoft Store build (STORE, from Windows/Store/build-msix.ps1) is updated by the Store,
/// and gets triage: links, sign-in start and the triage command from its package manifest instead of HKCU writes.
public static class Flavor
{
#if STORE
    public static readonly bool IsStore = true;
#else
    public static readonly bool IsStore = false;
#endif

    /// What other programs (a terminal, an AI agent's hook, the triage.cmd shim) should run to reach Triage. The Store
    /// copy lives in a WindowsApps folder that changes with every update and can't be started from outside, so there
    /// it's the triage.exe alias Windows keeps on PATH; otherwise this exe.
    public static string Exe => IsStore
        ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Microsoft", "WindowsApps", "triage.exe")
        : Environment.ProcessPath ?? @"C:\Program Files\Triage\Triage.exe";

    /// The Store page, for "Updates come from the Microsoft Store".
    public const string StoreLink = "ms-windows-store://pdp/?ProductId=9PH23BJ2138M";
}
