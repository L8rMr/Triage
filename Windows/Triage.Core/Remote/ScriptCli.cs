using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

// `triage overview`, `triage quit-app Chrome`: Triage from a script.
//
// The same list of things the connector gives an AI app, through the same local door, with switches of its own
// (Settings › AI › Scripts). Nothing is decided here: this only reads what was typed, and prints the answer. The Mac has
// the same (Sources/Triage/ScriptCLI.swift): change both together.

public static class ScriptCli
{
    public sealed class Wrong : Exception { public Wrong(string s) : base(s) { } }
    public sealed record Asked(JsonObject Args, bool Json, int? Every, bool Help);

    /// list_apps, typed as list-apps (or list_apps).
    public static ConnectorTool? Tool(string word) => ConnectorTool.Named(word.ToLowerInvariant().Replace('-', '_')) is { Cat: not "always" } t ? t : null;
    public static string Typed(string name) => name.Replace('_', '-');
    static JsonObject Props(ConnectorTool t) => t.Schema["properties"] as JsonObject ?? new();
    static List<string> Need(ConnectorTool t) => (t.Schema["required"] as JsonArray)?.Select(x => x!.ToString()).ToList() ?? new();

    // MARK: Reading what was typed

    public static Asked Read(ConnectorTool t, IReadOnlyList<string> words, string here)
    {
        var props = Props(t); var need = Need(t); var a = new JsonObject(); var loose = new List<string>();
        bool json = false, help = false, plain = false; int? every = null; var i = 0;
        string Type(string k) => (props[k] as JsonObject)?["type"]?.ToString() ?? "string";
        void Put(string k, string v)
        {
            switch (Type(k))
            {
                case "integer": a[k] = long.TryParse(v, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out var n) ? n : throw new Wrong($"--{Typed(k)} has to be a whole number."); break;
                case "boolean": a[k] = v.ToLowerInvariant() switch { "true" or "yes" => true, "false" or "no" => false, _ => throw new Wrong($"--{Typed(k)} has to be true or false.") }; break;
                case "array": if (a[k] is JsonArray l) l.Add(Place(k, v, here)); else a[k] = new JsonArray(Place(k, v, here)); break;
                default: a[k] = Place(k, v, here); break;
            }
        }
        while (i < words.Count)
        {
            var w = words[i++];
            if (plain || !w.StartsWith('-') || w == "-" || long.TryParse(w, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out _)) { loose.Add(w); continue; }
            if (w == "--") { plain = true; continue; }
            if (w is "-h" or "--help") { help = true; continue; }
            var bare = w.TrimStart('-'); var cut = bare.IndexOf('=');
            var name = (cut >= 0 ? bare[..cut] : bare).ToLowerInvariant().Replace('-', '_'); var given = cut >= 0 ? bare[(cut + 1)..] : null;
            if (name == "json" && given == null) { json = true; continue; }
            string Value() => given ?? (i < words.Count ? words[i++] : throw new Wrong($"--{Typed(name)} needs something after it."));
            if (name == "every")
            {
                every = int.TryParse(Value(), NumberStyles.None, CultureInfo.InvariantCulture, out var n) && n is >= 1 and <= 86_400 ? n : throw new Wrong("--every takes a number of seconds.");
                continue;
            }
            if (props[name] == null) throw new Wrong($"{Typed(t.Name)} has no --{Typed(name)}.");
            if (Type(name) == "boolean" && given == null) a[name] = true; else Put(name, Value());
        }
        // what came without a name goes where something is still needed, in order; a list leaves room for what comes after it
        var open = need.Where(k => a[k] == null).ToList();
        while (loose.Count > 0)
        {
            if (open.Count == 0) throw new Wrong($"{Typed(t.Name)} doesn't take “{loose[0]}”.");
            var k = open[0]; open.RemoveAt(0);
            var n = Math.Min(loose.Count, Type(k) == "array" ? Math.Max(1, loose.Count - open.Count) : 1);
            foreach (var v in loose.Take(n)) Put(k, v);
            loose.RemoveRange(0, n);
        }
        if (!help)
        {
            if (need.FirstOrDefault(k => a[k] == null) is { } k) throw new Wrong($"{Typed(t.Name)} needs {k.Replace('_', ' ')}.\n\n{How(t)}");
            if (t.Problem(a) is { } p) throw new Wrong(p.Replace(t.Name, Typed(t.Name)));
        }
        return new(a, json, every, help);
    }

    /// A place typed from where you are, in full.
    static string Place(string k, string v, string here)
    {
        if (k is not ("path" or "paths" or "to" or "in" or "folder") || v.Length == 0) return v;
        if (v == "~" || v.StartsWith("~/") || v.StartsWith(@"~\")) v = Platform.Home + v[1..];
        try { return Path.GetFullPath(v, here); } catch { return v; }
    }

    // MARK: Printing

    /// For reading. (For a program: --json.)
    public static string Show(JsonObject o) => o.Count == 1 && Word(o.First().Value) is { } s ? s : Lines(o, 0) is { Count: > 0 } l ? string.Join("\n", l) : "Nothing";
    static string? Word(JsonNode? v)
    {
        if (v == null) return "";
        if (v is not JsonValue) return null;
        switch (v.GetValueKind())
        {
            case JsonValueKind.String: return v.ToString();
            case JsonValueKind.True: return "yes";
            case JsonValueKind.False: return "no";
            case JsonValueKind.Null: return "";
        }
        var d = double.Parse(v.ToJsonString(), CultureInfo.InvariantCulture);
        return d == Math.Round(d) && Math.Abs(d) < 1e15 ? ((long)d).ToString(CultureInfo.InvariantCulture) : d.ToString("F1", CultureInfo.InvariantCulture);
    }
    static string Label(string k) { var s = k.Replace('_', ' '); return s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..]; }
    /// Names first, then the rest by letter: the same every time.
    static List<string> Order(IEnumerable<string> keys)
    {
        var first = new[] { "name", "title", "path", "port", "id" };
        return keys.OrderBy(k => Array.IndexOf(first, k) is >= 0 and var n ? n : 9).ThenBy(k => k, StringComparer.Ordinal).ToList();
    }
    static List<string> Lines(JsonObject o, int by)
    {
        var pad = new string(' ', by); var keys = Order(o.Select(x => x.Key)); var r = new List<string>();
        foreach (var k in keys) if (Word(o[k]) is { Length: > 0 } s) r.Add($"{pad}{Label(k)}: {s.Replace("\n", $"\n{pad}  ")}");
        foreach (var k in keys.Where(k => Word(o[k]) == null))
            if (o[k] is JsonObject { Count: > 0 } d) { r.Add(""); r.Add(pad + Label(k)); r.AddRange(Lines(d, by + 2)); }
            else if (o[k] is JsonArray { Count: > 0 } l) { r.Add(""); r.Add(pad + Label(k)); r.AddRange(List(l, by + 2)); }
        if (r.Count > 0 && r[0] == "") r.RemoveAt(0);
        return r;
    }
    static List<string> List(JsonArray l, int by)
    {
        var pad = new string(' ', by);
        if (l.Any(x => x is not JsonObject)) return l.Select(x => pad + (Word(x) ?? x!.ToJsonString(ConnectorWire.Plain))).ToList();
        var rows = l.Cast<JsonObject>().ToList();
        // a table when every row is flat; otherwise one after another
        if (rows.Any(x => x.Any(y => Word(y.Value) == null))) return rows.SelectMany((x, n) => (n == 0 ? Array.Empty<string>() : new[] { "" }).Concat(Lines(x, by))).ToList();
        var cols = Order(rows.SelectMany(x => x.Select(y => y.Key)).Distinct());
        var cells = rows.Select(x => cols.Select(c => (Word(x[c]) ?? "").Replace("\n", " ")).ToList()).ToList();
        var wide = cols.Select((c, n) => Math.Max(c.Length, cells.Max(x => x[n].Length))).ToList();
        string Row(List<string> c) => (pad + string.Concat(c.Select((x, n) => n == c.Count - 1 ? x : x.PadRight(wide[n] + 2)))).TrimEnd(' ');
        return cells.Select(Row).Prepend(Row(cols.Select(c => c.Replace('_', ' ').ToUpperInvariant()).ToList())).ToList();
    }

    // MARK: Help

    public static string List() => string.Join("\n", ConnectorTool.All.Where(t => t.Cat != "always").Select(t => "  triage " + Usage(t).PadRight(Math.Max(40, Usage(t).Length + 1)) + Title(t)));
    static string Title(ConnectorTool t) => t.Shown["title"]?.ToString() ?? "";
    static string Usage(ConnectorTool t) => string.Join(" ", Need(t).Select(k => $"<{k}{((Props(t)[k] as JsonObject)?["type"]?.ToString() == "array" ? "…" : "")}>").Prepend(Typed(t.Name)));
    public static string How(ConnectorTool t)
    {
        var props = Props(t); var need = Need(t); var s = new StringBuilder($"triage {Usage(t)}\n  {Title(t)}\n");
        static string? Words(JsonNode? p) => p?["enum"] is JsonArray e ? string.Join("|", e.Select(x => x!.ToString())) : null;
        foreach (var k in props.Select(x => x.Key).Where(k => !need.Contains(k)).Order(StringComparer.Ordinal))
        {
            var kind = Words(props[k]) ?? props[k]!["type"]!.ToString() switch { "integer" => "number", "boolean" => "", _ => "text" };
            s.Append($"  --{Typed(k)}{(kind.Length == 0 ? "" : " " + kind)}\n");
        }
        foreach (var k in need) if (Words(props[k]) is { } e) s.Append($"  <{k}>: {e.Replace("|", ", ")}\n");
        return s + "  --json        for a program to read\n  --every 5     again every 5 seconds, until you stop it";
    }

    // MARK: Doing it

    /// What the app says is for an AI to read; you're the person.
    public static string ToYou(string s) => s.Replace(" Don't ask again unless they bring it up.", "").Replace("They said no", "You said no").Replace(" Ask the person to open it.", "");

    /// null: not one of ours.
    public static int? Run(string[] args, Func<JsonObject, JsonObject> ask, Action<string> output, Action<string> error, int pause = 3000)
    {
        if (args.Length == 0) return null;
        if (args[0] is "tools" or "commands") { output(List()); return 0; }
        if (Tool(args[0]) is not { } t) return null;
        Asked r;
        try { r = Read(t, args[1..], Environment.CurrentDirectory); } catch (Wrong e) { error("triage: " + e.Message); return 64; }
        if (r.Help) { output(How(t)); return 0; }
        JsonObject Call(string tool, JsonObject a) => ask(new() { ["connector"] = new JsonObject { ["as"] = ConnectorStore.Script, ["client"] = "", ["tool"] = tool, ["args"] = a.DeepClone() } });
        while (true)
        {
            var told = 0; void Wait() { if (Interlocked.Exchange(ref told, 1) == 0) error("Waiting for your answer, here or on your phone…"); }
            JsonObject o;
            using (var slow = new Timer(_ => Wait(), null, t.Cat is "look" or "names" or "contents" ? Timeout.Infinite : 2000, Timeout.Infinite)) o = Call(t.Name, r.Args);
            while (o["data"] is JsonObject w && w.Str("status") == "waiting" && w.Str("request_id") is { } id) { Wait(); Thread.Sleep(pause); o = Call("check_request", new() { ["id"] = id }); }
            var good = o.Bool("ok") == true; var d = o["data"] as JsonObject ?? new(); var words = ToYou(o.Str("error") ?? "Triage couldn't do that");
            if (r.Json) output(good ? d.ToJsonString(ConnectorWire.Plain) : new JsonObject { ["error"] = words }.ToJsonString(ConnectorWire.Plain)); else if (good) output(Show(d)); else error("triage: " + words);
            if (r.Every is not { } n) return good ? 0 : 1;
            Thread.Sleep(n * 1000); if (!r.Json) output("");
        }
    }
}
