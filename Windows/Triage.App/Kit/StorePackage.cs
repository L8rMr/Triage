using System;
using System.Threading.Tasks;

namespace Triage.App;

/// The Store build's ties to its package: the sign-in start task and how Windows started this copy.
/// Only call these when Flavor.IsStore (an unpackaged Triage.exe has no package to ask).
public static class StorePackage
{
    const string TaskId = "TriageAtSignIn";   // Windows/Store/Package.appxmanifest

    static global::Windows.ApplicationModel.StartupTask? Find()
    {
        try { return Task.Run(() => global::Windows.ApplicationModel.StartupTask.GetAsync(TaskId).AsTask()).Result; } catch { return null; }
    }

    public static bool OpensAtSignIn => Find()?.State is global::Windows.ApplicationModel.StartupTaskState.Enabled or global::Windows.ApplicationModel.StartupTaskState.EnabledByPolicy;

    /// Turns the start task on or off; says why when Windows won't (the person turned it off in Task Manager, or a policy).
    public static void SetOpensAtSignIn(bool on)
    {
        var t = Find() ?? throw new InvalidOperationException("Windows didn't find Triage's startup task.");
        if (!on) { t.Disable(); return; }
        var s = Task.Run(() => t.RequestEnableAsync().AsTask()).Result;
        if (s == global::Windows.ApplicationModel.StartupTaskState.DisabledByUser)
            throw new InvalidOperationException("Turned off in Task Manager › Startup apps. Turn Triage on there.");
        if (s == global::Windows.ApplicationModel.StartupTaskState.DisabledByPolicy)
            throw new InvalidOperationException("Your organization doesn't allow apps to open at sign-in.");
    }

    /// How Windows started this copy: at sign-in (stay in the tray), from a triage: link (its URI), or neither.
    public static (bool AtSignIn, string? Link) Activation()
    {
        try
        {
            var e = global::Windows.ApplicationModel.AppInstance.GetActivatedEventArgs();
            if (e?.Kind == global::Windows.ApplicationModel.Activation.ActivationKind.StartupTask) return (true, null);
            if (e is global::Windows.ApplicationModel.Activation.IProtocolActivatedEventArgs p) return (false, p.Uri?.AbsoluteUri);
        }
        catch { }
        return (false, null);
    }
}
