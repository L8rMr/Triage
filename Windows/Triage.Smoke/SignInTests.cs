using Triage.Remote;

namespace Triage;

/// A password box or admin prompt waiting with nobody there. The Mac runs the same cases (--signin-check).
public static class SignInTests
{
    public static int Run()
    {
        var bad = 0;
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} sign-in: {what}"); if (!ok) bad++; }
        var box = new SignIn("password", "Chrome"); var page = new SignIn("page", "Chrome"); var admin = new SignIn("admin", "Windows");
        // each step: seconds since you left, what's on screen. Answers when your phone hears.
        List<double> Heard(double away, double until, Func<double, SignIn?> at, Func<double, double>? idle = null)
        {
            var r = new SignInRule(); var o = new List<double>();
            for (var t = 0.0; t <= until; t += 4) if (r.Tick(1000 + t, idle?.Invoke(t) ?? t, away, at(t)) != null) o.Add(t);
            return o;
        }
        bool Is(List<double> a, params double[] b) => a.SequenceEqual(b);
        Check(Is(Heard(30, 600, t => t >= 60 ? box : null), 72), "an AI reaches a password box while you're out: once, after it's stayed a moment");
        Check(Is(Heard(30, 600, t => t >= 12 ? box : null), 32), "not before you count as away");
        Check(Is(Heard(30, 600, _ => box), 120), "a sign-in you left open yourself gets two minutes");
        Check(Is(Heard(300, 600, _ => box), 300), "or your own time, if that's longer");
        Check(Is(Heard(30, 600, _ => admin), 20) && Is(Heard(300, 600, _ => admin), 20), "an admin prompt doesn't wait for you to count as away");
        Check(Is(Heard(30, 600, t => t is >= 60 and < 70 ? box : null)), "gone in ten seconds: nothing");
        Check(Is(Heard(30, 600, t => t >= 60 ? (t < 100 ? page : box) : null), 72), "the page and then its password box are one sign-in");
        Check(Is(Heard(30, 600, t => t is >= 60 and < 100 or >= 200 ? box : null), 72, 212), "a second one later is news again");
        Check(Is(Heard(30, 600, t => t >= 60 ? box : null, t => 2)), "someone's there: never");
        Check(Is(Heard(30, 600, t => t >= 60 ? box : null, t => t < 300 ? t : t - 300), 72, 420), "you came back, used it, and left it there");
        var f = new SignInRule(); f.Tick(1000, 40, 30, null); f.Tick(1004, 44, 30, box); var one = f.Tick(1016, 56, 30, box); f.Failed(1016);
        Check(one != null && f.Tick(1040, 80, 30, box) == null && f.Tick(1080, 120, 30, box) != null, "couldn't send: again a minute later");
        foreach (var t in new[] { "Sign in - Google Accounts", "Sign in to GitHub · GitHub", "Amazon Sign-In", "Log in | Facebook", "Facebook - log in or sign up", "Login", "Sign in to your account", "Verify it's you", "Just a moment...", "Two-factor authentication · GitHub", "Enter your password", "Okta - Sign In", "Verification code" })
            Check(SignInRule.SignInPage(t), $"“{t}” is a sign-in");
        foreach (var t in new[] { "How to log in to your router", "Why can't I sign in", "Login page design ideas for 2026", "Inbox (3) - Gmail", "The history of the password", "Signal vs. noise", "Blog in", "Sign in sheet template free download", "" })
            Check(!SignInRule.SignInPage(t), $"“{t}” isn't");
        Check(SignInWatch.Page("Sign in - Google Accounts - Google Chrome") == "Sign in - Google Accounts" && SignInWatch.Page("Login and 2 more pages - Personal - Microsoft\u200b Edge") == "Login"
            && SignInWatch.Page("Sign in to your account - Personal - Microsoft\u200b Edge") == "Sign in to your account" && SignInWatch.Page("Log in — Mozilla Firefox") == "Log in", "the page's name, without the browser's");
        Check(SignInRule.Words(box, "PC").Message == "Chrome is waiting for a password on the PC.", "says which app, and nothing else");
        if (OperatingSystem.IsWindows()) { try { SignInWatch.Waiting(); Check(true, "looks at this screen without trouble"); } catch (Exception e) { Check(false, "looks at this screen: " + e); } }
        return bad;
    }
}
