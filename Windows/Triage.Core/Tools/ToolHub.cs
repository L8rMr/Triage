using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Microsoft.Win32;
using Triage.Remote;

namespace Triage.Remote
{
    public static partial class RemoteApi
    {
        public static readonly string[] ToolReadOps = { "toolDiskMap", "toolScan", "toolApps", "toolStartup", "toolNetwork", "toolPorts", "toolHistory",
                                                        "toolDrives", "toolWifi", "toolSound", "toolTidy", "toolRules", "convertTargets", "renamePreview", "jobState", "toolReport", "toolGame", "toolStats", "toolExposure" };
        public static readonly string[] ToolWriteOps = { "uninstallApp", "startupSet", "loginItemRemove", "portKill", "docker", "wifiPower",
                                                         "wifiJoin", "soundSet", "tidyApply", "ruleSet", "ruleRun", "convert", "batchRename", "reportAct", "toolTerm" };

        static async Task<D?> Tools(string op, JsonObject a, Session s)
        {
            var hub = ToolHub.Shared;
            return op switch
            {
                "toolDiskMap" => await Task.Run(() => hub.DiskMap(a)),
                "toolScan" => hub.Scan(a),
                "toolApps" => await Task.Run(() => hub.Apps(a)),
                "uninstallApp" => hub.Uninstall(a, s),
                "toolStartup" => await Task.Run(hub.Startup),
                "startupSet" => hub.StartupSet(a, s),
                "loginItemRemove" => hub.LoginItemRemove(a, s),
                "toolNetwork" => await Task.Run(hub.Network),
                "toolPorts" => await Task.Run(hub.Ports),
                "toolTerm" => await PocketTerminal.Shared.Handle(a, s),
                "portKill" => hub.PortKill(a, s),
                "docker" => await Task.Run(() => hub.Docker(a, s)),
                "toolHistory" => hub.History(a),
                "toolDrives" => await Task.Run(() => hub.Drives(a)),
                "toolWifi" => await Task.Run(() => hub.Wifi(a)),
                "wifiPower" => await Task.Run(() => hub.WifiPower(a, s)),
                "wifiJoin" => await Task.Run(() => hub.WifiJoin(a, s)),
                "toolSound" => await Task.Run(hub.Sound),
                "soundSet" => await Task.Run(() => hub.SoundSet(a)),
                "toolTidy" => await Task.Run(hub.Tidy),
                "tidyApply" => await Task.Run(() => hub.TidyApply(a, s)),
                "toolRules" => hub.Rules(),
                "ruleSet" => hub.RuleSet(a),
                "ruleRun" => await Task.Run(() => hub.RuleRun(a, s)),
                "convertTargets" => hub.ConvertTargets(a),
                "convert" => hub.Convert(a, s),
                "renamePreview" => hub.Rename(a, s, false),
                "batchRename" => await Task.Run(() => hub.Rename(a, s, true)),
                "jobState" => hub.JobState(a),
                "toolReport" => await Task.Run(() => Reports.Build(a.Str("id") ?? "").Wire()),
                "toolStats" => Tally.Shared is { } t ? await Task.Run(() => { Hooks.Stats?.Invoke(); return t.Wire(a.Str("span") ?? "week", a.Int("back") ?? 0, DateTime.Now); }) : throw new RemoteError("Nothing to count yet"),
                "reportAct" => await Task.Run(() =>
                {
                    var said = Reports.Act(a.Str("id") ?? "", a.Str("act") ?? "");
                    RemoteServer.Shared.Record(s.DeviceName, said);
                    return new D { ["said"] = said };
                }),
                _ => null,
            };
        }
    }
}

namespace Triage
{
    /// Every tool, reachable from the phone (and used by the PC's own screens): one model per tool, kept alive here.
    public sealed partial class ToolHub
    {
        public static readonly ToolHub Shared = new();
        static void Fail(string m) => throw new RemoteError(m);
        static string Home(string? p) => string.IsNullOrEmpty(p) ? Platform.Home : RemoteApi.Expand(p)!;

        // MARK: Disk Map

        public readonly DiskMapModel Disk = new();

        public D DiskMap(JsonObject a)
        {
            var u = Home(a.Str("path"));
            if (a.Bool("refresh") == true) Disk.Load(u, true);
            else if (!string.Equals(Disk.Root, u, StringComparison.OrdinalIgnoreCase) || (!Disk.Loading && Disk.Nodes.Count == 0)) Disk.Load(u);
            var nodes = Disk.Nodes.Take(250).Select(n => new D { ["path"] = n.Path, ["name"] = n.Name, ["size"] = (double)n.Size, ["dir"] = n.Dir }).ToList();
            return new D { ["path"] = Disk.Root, ["loading"] = Disk.Loading, ["scanned"] = Disk.Scanned, ["nodes"] = nodes };
        }

        // MARK: Duplicates and Forgotten Files

        public readonly DupModel Dup = new();
        public readonly ForgottenModel Forgotten = new();

        public D Scan(JsonObject a)
        {
            var kind = a.Str("kind") ?? "dupes";
            var action = a.Str("action") ?? "state";
            if (kind == "dupes")
            {
                if (action == "start") { Dup.Root = Home(a.Str("root")); Dup.MinMB = a.Dbl("minMB") ?? 1; Dup.Scan(); }
                else if (action == "stop") Dup.Stop();
                var groups = Dup.Groups.Take(300).Select(g => g.Select(f => new D { ["path"] = f.Path, ["size"] = (double)f.Size, ["modified"] = f.Modified }).ToList()).ToList();
                return new D { ["running"] = Dup.Scanning, ["status"] = Dup.Status, ["root"] = Dup.Root, ["wasted"] = (double)Dup.Wasted, ["groups"] = groups };
            }
            if (action == "start") { Forgotten.Months = a.Int("months") ?? 12; Forgotten.MinMB = a.Int("minMB") ?? 50; Forgotten.Run(); }
            var items = Forgotten.Items.OrderByDescending(i => i.Size).Take(500).Select(i => new D { ["path"] = i.Path, ["size"] = (double)i.Size, ["used"] = i.Touched }).ToList();
            return new D { ["running"] = Forgotten.Searching, ["items"] = items };
        }

        // MARK: Uninstaller

        public readonly UninstallModel Uninstaller = new();

        public D Apps(JsonObject a)
        {
            if (a.Bool("refresh") == true || (Uninstaller.Apps.Count == 0 && !Uninstaller.Loading)) Uninstaller.Load();
            var list = Uninstaller.Apps.Select(x =>
            {
                var d = new D { ["path"] = x.Id, ["name"] = x.Name, ["size"] = (double)x.Size, ["leftovers"] = x.Leftovers.Count, ["leftoverBytes"] = (double)x.LeftoverBytes };
                if (x.Version != null) d["version"] = x.Version;
                if (x.Publisher != null) d["bundleID"] = x.Publisher;
                if (x.LastUsed is double u) d["used"] = u;
                return d;
            }).ToList();
            return new D { ["loading"] = Uninstaller.Loading, ["apps"] = list };
        }

        public D Uninstall(JsonObject a, Session s)
        {
            if (a.Str("confirm") != "REMOVE") Fail("Confirm on the phone first");
            var app = Uninstaller.Apps.FirstOrDefault(x => x.Id == a.Str("path"));
            if (app == null) Fail("That app isn't in the list any more");
            if (app!.SystemComponent) Fail("That one stays");
            Uninstaller.Uninstall(app);
            RemoteServer.Shared.Record(s.DeviceName, $"Started uninstalling {app.Name}");
            return new D { ["removed"] = app.Name, ["note"] = "Its uninstaller opened on the PC: finish there if it asks anything." };
        }

        // MARK: Startup

        public readonly StartupModel StartupM = new();

        public D Startup()
        {
            StartupM.Load();
            var items = StartupM.Items.Select(i => new D
            {
                ["id"] = i.Id, ["label"] = i.Label, ["program"] = i.Program, ["scope"] = i.Scope, ["kind"] = i.Kind, ["enabled"] = i.Enabled,
                ["running"] = i.Running, ["canToggle"] = i.CanToggle, ["vendor"] = i.Vendor,
            }).ToList();
            return new D { ["items"] = items, ["login"] = StartupM.Items.Where(i => i.Kind == "Startup folder").Select(i => i.Label).ToList() };
        }

        public D StartupSet(JsonObject a, Session s)
        {
            var item = StartupM.Items.FirstOrDefault(i => i.Id == a.Str("id"));
            if (Flavor.IsStore) Fail("On this PC, switch startup apps in Windows Settings › Apps › Startup");
            if (item == null || !item.CanToggle) Fail("Only your own startup items can be switched");
            var on = a.Bool("on") ?? true;
            StartupM.SetEnabled(item!, on);
            RemoteServer.Shared.Record(s.DeviceName, $"{(on ? "Turned on" : "Turned off")} startup item {item!.Label}");
            return new D();
        }

        public D LoginItemRemove(JsonObject a, Session s)
        {
            var item = StartupM.Items.FirstOrDefault(i => i.Label == a.Str("name") && i.Kind == "Startup folder");
            if (item == null) Fail("That startup item is gone");
            StartupM.Remove(item!);
            RemoteServer.Shared.Record(s.DeviceName, $"Removed startup item {item!.Label}");
            return new D();
        }

        // MARK: Network and Ports

        public readonly NetworkModel Net = new();
        public readonly PortsModel PortsM = new();

        public D Network()
        {
            Net.Sample();
            var apps = Net.Apps.Take(60).Select(x => new D { ["name"] = x.Name, ["down"] = x.Down, ["up"] = x.Up, ["received"] = (double)x.Received, ["sent"] = (double)x.Sent, ["connections"] = x.Connections }).ToList();
            return new D { ["available"] = Net.Available, ["apps"] = apps };
        }

        public D Ports()
        {
            PortsM.Refresh();
            var l = PortsM.Listeners.Select(x => new D { ["pid"] = x.Pid, ["command"] = x.Command, ["app"] = x.App, ["host"] = x.Host, ["port"] = x.Port, ["local"] = x.LocalOnly }).ToList();
            var c = PortsM.Containers.Select(x => new D { ["id"] = x.Id, ["name"] = x.Name, ["image"] = x.Image, ["status"] = x.Status, ["ports"] = x.Ports, ["running"] = x.Running }).ToList();
            return new D { ["listeners"] = l, ["containers"] = c, ["docker"] = PortsM.DockerPath != null };
        }

        public D PortKill(JsonObject a, Session s)
        {
            var l = PortsM.Listeners.FirstOrDefault(x => x.Pid == a.Int("pid"));
            if (l == null) Fail("That server already stopped");
            if (l!.Pid <= 4 || l.Pid == Environment.ProcessId) Fail("That one stays");
            PortsM.Kill(l);
            RemoteServer.Shared.Record(s.DeviceName, $"Stopped {l.App} on port {l.Port}");
            return new D();
        }

        public D Docker(JsonObject a, Session s)
        {
            var c = PortsM.Containers.FirstOrDefault(x => x.Id == a.Str("id"));
            var verb = a.Str("verb");
            if (c == null || verb is not ("start" or "stop" or "restart")) Fail("That container is gone");
            PortsM.DockerRun(verb!, c!);
            RemoteServer.Shared.Record(s.DeviceName, $"Docker {verb}: {c!.Name}");
            return new D();
        }

        // MARK: History and drives

        public D History(JsonObject a)
        {
            var hours = Math.Clamp(a.Dbl("hours") ?? 24, 1, 24 * 14);
            var cutoff = Time.Now - hours * 3600;
            var all = HealthLog.Shared.Samples.Where(x => x.T >= cutoff).ToList();
            var step = Math.Max(1, all.Count / 300);
            var pts = new List<D>();
            for (var i = 0; i < all.Count; i += step)
            {
                var x = all[i];
                var d = new D { ["t"] = x.T, ["bpm"] = x.Bpm, ["cpu"] = x.Cpu, ["mem"] = x.Mem, ["health"] = x.Health };
                if (x.Top != null) d["top"] = x.Top;
                pts.Add(d);
            }
            return new D { ["samples"] = pts, ["hours"] = hours };
        }

        public readonly DriveHealthModel DriveHealth = new();

        public D Drives(JsonObject a)
        {
            if (a.Bool("refresh") == true || DriveHealth.Drives.Count == 0) DriveHealth.Load();
            var drives = DriveHealth.Drives.Select(d =>
            {
                var o = new D
                {
                    ["id"] = d.Id, ["name"] = d.Name, ["bus"] = d.Bus, ["internal"] = d.Internal, ["ssd"] = d.Ssd, ["size"] = (double)d.Size,
                    ["smart"] = d.Health, ["level"] = d.Level, ["summary"] = d.Summary, ["notes"] = d.Notes,
                };
                if (d.Wear is int w) o["percentUsed"] = w;
                if (d.Hours is long hh) o["hours"] = hh;
                if (d.Temp is int t) o["temp"] = t;
                if (d.ReadErrors is long re) o["mediaErrors"] = re;
                if (d.Written is double wr) o["written"] = wr;
                return o;
            }).ToList();
            var vols = DriveHealth.Volumes.Select(v => new D { ["name"] = v.Name, ["path"] = v.Path, ["format"] = v.Format, ["total"] = (double)v.Total, ["free"] = (double)v.Free, ["importantFree"] = (double)v.Free }).ToList();
            return new D { ["drives"] = drives, ["volumes"] = vols, ["snapshots"] = DriveHealth.RestorePoints, ["smartctl"] = true, ["loading"] = false };
        }

        // MARK: Wi-Fi

        public D Wifi(JsonObject a)
        {
            var w = WiFi.Shared;
            w.Refresh(a.Bool("scan") == true);
            var nets = w.Networks.Select(n => new D { ["ssid"] = n.Ssid, ["rssi"] = n.Rssi, ["secure"] = n.Secure, ["known"] = n.Known, ["channel"] = n.Channel, ["bars"] = n.Bars }).ToList();
            var d = new D { ["power"] = w.PowerOn, ["rssi"] = w.Rssi, ["txRate"] = w.TxRate, ["networks"] = nets, ["scanning"] = false, ["locationAllowed"] = w.LocationAllowed };
            if (w.Ssid != null) d["ssid"] = w.Ssid;
            if (w.Ip != null) d["ip"] = w.Ip;
            if (w.Message != null) d["message"] = w.Message;
            return d;
        }

        public D WifiPower(JsonObject a, Session s)
        {
            var on = a.Bool("on") ?? true;
            if (!on && s.OverLAN) Fail("Your phone is reaching the PC over Wi-Fi: turning it off would cut you off");
            WiFi.Shared.SetPower(on);
            RemoteServer.Shared.Record(s.DeviceName, on ? "Turned Wi-Fi on" : "Turned Wi-Fi off");
            return new D();
        }

        public D WifiJoin(JsonObject a, Session s)
        {
            var ssid = a.Str("ssid");
            var net = WiFi.Shared.Networks.FirstOrDefault(n => n.Ssid == ssid);
            if (net == null) Fail("Scan again: that network isn't in range");
            var pw = a.Str("password");
            WiFi.Shared.Join(net!, string.IsNullOrEmpty(pw) ? null : pw);
            RemoteServer.Shared.Record(s.DeviceName, $"Joined Wi-Fi {ssid}");
            return new D { ["message"] = WiFi.Shared.Message ?? "", ["ssid"] = WiFi.Shared.Ssid ?? "" };
        }

        // MARK: Sound

        public D Sound()
        {
            var m = Mixer.Shared;
            m.Refresh();
            var apps = m.Apps.Select(x => new D { ["id"] = x.Id, ["name"] = x.Name, ["playing"] = x.Playing, ["level"] = (double)x.Level }).ToList();
            var devs = m.Devices.Select((x, i) => new D { ["id"] = i, ["name"] = x.Name }).ToList();
            var d = new D { ["master"] = (double)m.Master, ["muted"] = m.Muted, ["output"] = m.OutputIndex, ["devices"] = devs, ["apps"] = apps, ["supported"] = m.Supported };
            if (m.Problem != null) d["problem"] = m.Problem;
            return d;
        }

        public D SoundSet(JsonObject a)
        {
            var m = Mixer.Shared;
            if (a.Dbl("master") is double v) m.SetMaster((float)Math.Clamp(v, 0, 1));
            if (a.Bool("muted") is bool mute) m.SetMute(mute);
            if (a.Int("output") is int o) m.SetOutput(o);
            if (a.Str("app") is string id && a.Dbl("level") is double lv) m.SetLevel(id, (float)Math.Clamp(lv, 0, 1));
            if (a.Bool("reset") == true) m.ResetAll();
            return Sound();
        }

        // MARK: Tidy and Autopilot

        List<TidyItem> lastPlan = new();

        public D Tidy()
        {
            lastPlan = Tidier.Plan();
            var items = lastPlan.Take(600).Select(i =>
            {
                var d = new D { ["path"] = i.Path, ["name"] = i.Name, ["size"] = (double)i.Size, ["kind"] = i.Kind, ["added"] = i.Added, ["flags"] = i.Flags };
                if (i.Source != null) d["source"] = i.Source;
                return d;
            }).ToList();
            return new D { ["items"] = items };
        }

        public D TidyApply(JsonObject a, Session s)
        {
            var want = a.Strs("paths").ToHashSet(StringComparer.OrdinalIgnoreCase);
            var list = lastPlan.Where(i => want.Contains(i.Path)).ToList();
            if (list.Count == 0) Fail("Nothing picked (or Downloads changed: refresh)");
            var moved = Tidier.Apply(list);
            RemoteServer.Shared.Record(s.DeviceName, $"Tidied {moved.Count} downloads into folders");
            Hooks.Toast?.Invoke($"Tidied {moved.Count} file{(moved.Count == 1 ? "" : "s")} from your iPhone", () => FileOps.MoveBack(moved));
            return RemoteUndo.Able(new D { ["moved"] = moved.Count }, $"Tidied {moved.Count} download{(moved.Count == 1 ? "" : "s")}", moved);
        }

        public D Rules()
        {
            var store = RuleStore.Shared;
            return new D
            {
                ["rules"] = store.Rules.Select(r =>
                {
                    var d = new D { ["id"] = r.Id, ["name"] = r.Name, ["enabled"] = r.Enabled, ["sentence"] = r.Sentence, ["action"] = r.Action, ["lastCount"] = r.LastCount, ["waiting"] = store.Matches(r, true).Count };
                    if (r.LastRun is double t) d["lastRun"] = t;
                    return d;
                }).ToList(),
            };
        }

        public D RuleSet(JsonObject a)
        {
            var r = RuleStore.Shared.Rules.FirstOrDefault(x => x.Id == a.Str("id"));
            if (r == null) Fail("That rule is gone");
            if (a.Bool("enabled") is bool on) { r!.Enabled = on; RuleStore.Shared.Save(); }
            return Rules();
        }

        public D RuleRun(JsonObject a, Session s)
        {
            var r = RuleStore.Shared.Rules.FirstOrDefault(x => x.Id == a.Str("id"));
            if (r == null) Fail("That rule is gone");
            if (!r!.Enabled) Fail($"“{r.Name}” is switched off. Switch it on first, then run it.");
            if (r.Action != "trash" && string.IsNullOrEmpty(r.Destination)) Fail("This rule has no destination yet. Set it on the PC.");
            var moved = RuleStore.Shared.Run(r);
            if (moved.Count > 0) Hooks.Toast?.Invoke($"Autopilot “{r.Name}”: {moved.Count} file{(moved.Count == 1 ? "" : "s")}", () => { FileOps.MoveBack(moved); RemoteUndo.Rest(moved.Select(m => m.from)); });
            RemoteServer.Shared.Record(s.DeviceName, $"Ran Autopilot rule “{r.Name}” ({r.LastCount} files)");
            return RemoteUndo.Able(new D { ["moved"] = r.LastCount }, $"Ran “{r.Name}”", moved);
        }

        // MARK: Converter (start, then poll)

        sealed class Job { public int Total, Finished; public List<string> Failed = new(), Outputs = new(); public bool Running = true; }
        readonly ConcurrentDictionary<string, Job> jobs = new();

        public D ConvertTargets(JsonObject a)
        {
            var paths = a.Strs("paths");
            var fams = paths.Select(Converter.FamilyOf).ToHashSet();
            if (paths.Count == 0 || fams.Contains("unknown")) Fail("Triage can't convert one of these files");
            IEnumerable<string>? common = null;
            foreach (var f in fams) common = common == null ? Converter.Outputs(f) : common.Intersect(Converter.Outputs(f));
            return new D { ["targets"] = (common ?? Enumerable.Empty<string>()).Select(e => new D { ["ext"] = e, ["label"] = Converter.Describe(e) }).ToList(), ["families"] = fams.ToList() };
        }

        public D Convert(JsonObject a, Session s)
        {
            var paths = a.Strs("paths").Where(File.Exists).ToList();
            var ext = a.Str("to");
            if (paths.Count == 0 || paths.Count > 200 || ext == null) Fail("Pick 1 to 200 files and a format");
            var quality = a.Dbl("quality") ?? 0.85;
            var id = Guid.NewGuid().ToString().ToUpperInvariant();
            var job = jobs[id] = new Job { Total = paths.Count };
            RemoteServer.Shared.Record(s.DeviceName, $"Converting {paths.Count} file{(paths.Count == 1 ? "" : "s")} to {ext!.ToUpperInvariant()}");
            _ = Task.Run(() =>
            {
                foreach (var p in paths)
                {
                    try { lock (job) job.Outputs.AddRange(Converter.Convert(p, ext, Path.GetDirectoryName(p)!, quality)); }
                    catch (Exception e) { lock (job) job.Failed.Add($"{Path.GetFileName(p)}: {e.Message}"); }
                    lock (job) job.Finished++;
                }
                job.Running = false;
            });
            return new D { ["job"] = id };
        }

        public D JobState(JsonObject a)
        {
            if (a.Str("job") is not string id || !jobs.TryGetValue(id, out var j)) { Fail("That job is gone"); return null!; }
            D d;
            lock (j) d = new D { ["total"] = j.Total, ["finished"] = j.Finished, ["failed"] = j.Failed.ToList(), ["outputs"] = j.Outputs.ToList(), ["running"] = j.Running };
            if (!j.Running) jobs.TryRemove(id, out _);
            return d;
        }

        // MARK: Batch Rename

        public D Rename(JsonObject a, Session s, bool apply)
        {
            var paths = a.Strs("paths");
            if (paths.Count == 0 || paths.Count > 1000) Fail("Pick 1 to 1000 files");
            var plan = BatchRename.Plan(paths, a.Str("pattern"), a.Str("find") ?? "", a.Str("replace") ?? "", a.Bool("regex") ?? false,
                                        a.Str("case") ?? "keep", a.Int("start") ?? 1, Math.Clamp(a.Int("pad") ?? 2, 1, 6));
            var preview = plan.Select(p => new D { ["path"] = p.Path, ["name"] = p.Name, ["clash"] = p.Clash }).ToList();
            if (!apply) return new D { ["preview"] = preview };
            var moves = new List<(string from, string to)>();
            var (renamed, skipped) = BatchRename.Apply(plan, moves);
            RemoteServer.Shared.Record(s.DeviceName, $"Batch renamed {renamed} file{(renamed == 1 ? "" : "s")}");
            return RemoteUndo.Able(new D { ["renamed"] = renamed, ["skipped"] = skipped }, $"Renamed {renamed} file{(renamed == 1 ? "" : "s")}", moves);
        }
    }
}
