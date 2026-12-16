using System.Globalization;
using System.Text.RegularExpressions;

namespace Triage;

/// Plain-English search, same words as the Mac's: "large pdfs from last month in downloads", "newest screenshots", ".psd over 1gb".
public sealed class SmartQuery
{
    public List<string> Terms = new(), Phrases = new(), Exts = new();
    public List<(string label, string[] exts)> Kinds = new();
    public string DateField = "modified";      // modified | created | accessed
    public string DateVerb = "edited";
    public DateTime? After, Before;
    public string? DateLabel;
    public long? MinSize, MaxSize;
    public string? SizeLabel;
    public string? Scope, ScopeLabel;
    public string? Order;                      // size-desc, size-asc, date-desc, date-asc
    public string? From;
    public string? Math;
    public bool Folders;

    public bool HasCriteria => Terms.Count > 0 || Phrases.Count > 0 || Kinds.Count > 0 || After != null || Before != null
                               || MinSize != null || MaxSize != null || From != null || Exts.Count > 0 || Scope != null || Folders;

    public List<string> Chips
    {
        get
        {
            var c = new List<string>();
            c.AddRange(Kinds.Select(k => k.label));
            if (Folders) c.Add("Folders");
            c.AddRange(Exts.Select(e => "." + e));
            if (DateLabel != null) c.Add(DateVerb == "edited" ? DateLabel : $"{DateVerb} {DateLabel}");
            if (SizeLabel != null) c.Add(SizeLabel);
            if (ScopeLabel != null) c.Add("in " + ScopeLabel);
            c.Add(Order switch { "size-desc" => "largest first", "size-asc" => "smallest first", "date-desc" => "newest first", "date-asc" => "oldest first", _ => "" });
            if (From != null) c.Add("from " + From);
            return c.Where(x => x.Length > 0).ToList();
        }
    }

    /// Every extension this query allows (empty: any).
    public HashSet<string> AllowedExts
    {
        get
        {
            var s = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var k in Kinds) foreach (var e in k.exts) s.Add(e);
            foreach (var e in Exts) s.Add(e);
            return s;
        }
    }
}

public static class SmartParser
{
    static readonly HashSet<string> Stop = new()
    {
        "a", "an", "the", "my", "me", "i", "of", "for", "with", "and", "or", "file", "files", "find", "show",
        "all", "that", "which", "some", "any", "called", "named", "about", "to", "on", "at", "is", "are",
        "was", "were", "stuff", "things", "where", "get", "open", "in", "inside", "from", "during", "ago",
        "please", "what", "whats", "what's", "can", "you", "give", "list", "display", "one", "ones", "most",
    };

    static (string, string[]) K(string label, params string[] e) => (label, e);

    static readonly (string, string[]) Pdf = K("PDFs", "pdf");
    static readonly (string, string[]) Img = K("Images", "jpg", "jpeg", "png", "gif", "heic", "heif", "webp", "bmp", "tif", "tiff", "avif", "raw", "cr2", "nef", "dng", "arw", "svg", "ico");
    static readonly (string, string[]) Vid = K("Videos", "mp4", "mov", "mkv", "avi", "wmv", "m4v", "webm", "flv", "mpg", "mpeg", "3gp", "ts", "mts");
    static readonly (string, string[]) Aud = K("Audio", "mp3", "m4a", "wav", "flac", "aac", "ogg", "wma", "aiff", "aif", "opus", "alac");
    static readonly (string, string[]) Doc = K("Documents", "doc", "docx", "pdf", "txt", "rtf", "odt", "pages", "md", "tex", "wpd");
    static readonly (string, string[]) Sheet = K("Spreadsheets", "xls", "xlsx", "xlsm", "csv", "ods", "numbers", "tsv");
    static readonly (string, string[]) Deck = K("Presentations", "ppt", "pptx", "key", "odp");
    static readonly (string, string[]) App = K("Apps", "exe", "msi", "appx", "msix", "lnk");
    static readonly (string, string[]) Code = K("Code", "cs", "py", "js", "ts", "tsx", "jsx", "swift", "java", "c", "cpp", "h", "hpp", "go", "rs", "rb", "php", "kt", "m", "sh", "ps1", "bat", "html", "css", "scss", "sql", "lua", "dart", "vue");
    static readonly (string, string[]) Arch = K("Archives", "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "cab");
    static readonly (string, string[]) Inst = K("Installers", "msi", "msix", "appx", "exe", "dmg", "pkg", "iso");
    static readonly (string, string[]) Shot = K("Screenshots", "png", "jpg");
    static readonly (string, string[]) Mail = K("Emails", "eml", "msg", "pst", "ost");
    static readonly (string, string[]) Font = K("Fonts", "ttf", "otf", "woff", "woff2", "fon");
    static readonly (string, string[]) Rom = K("ROMs & game discs", "iso", "gcm", "rvz", "wbfs", "ciso", "gcz", "nsp", "xci", "nds", "3ds", "cia", "gba", "gbc", "gb",
                                            "nes", "sfc", "smc", "n64", "z64", "v64", "md", "gen", "smd", "sms", "gg", "pce", "chd", "cue", "pbp", "cso", "ws", "wsc", "a26", "lnx", "32x");
    static readonly (string, string[]) Save = K("Game saves", "sav", "srm", "gci", "mcr", "mcd", "dsv", "state", "st0", "ss0");
    static readonly (string, string[]) Comic = K("Comics & magazines", "cbz", "cbr", "cb7", "cbt");
    static readonly (string, string[]) Book = K("Ebooks", "epub", "mobi", "azw", "azw3", "fb2", "djvu");
    static readonly (string, string[]) Word = K("Word documents", "doc", "docx", "pages", "odt", "rtf");
    static readonly (string, string[]) Excel = K("Spreadsheets", "xls", "xlsx", "xlsm", "numbers", "ods", "csv", "tsv");
    static readonly (string, string[]) Ppt = K("Presentations", "ppt", "pptx", "key", "odp");
    static readonly (string, string[]) Design = K("Design files", "psd", "ai", "sketch", "fig", "xd", "afdesign", "afphoto", "indd", "eps", "svg");
    static readonly (string, string[]) Raw = K("RAW photos", "cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2");
    static readonly (string, string[]) Gifs = K("GIFs", "gif");
    static readonly (string, string[]) Model3d = K("3D models", "stl", "obj", "fbx", "usdz", "blend", "3mf", "gltf", "glb", "step", "stp");
    static readonly (string, string[]) Sub = K("Subtitles", "srt", "vtt", "ass", "ssa", "sub");
    static readonly (string, string[]) Torrent = K("Torrents", "torrent");
    static readonly (string, string[]) Web = K("Web pages", "html", "htm", "mhtml", "url");
    static readonly (string, string[]) Md = K("Markdown & notes", "md", "markdown", "txt", "rtf");
    static readonly (string, string[]) Data = K("Data files", "json", "csv", "xml", "yaml", "yml", "sqlite", "db");
    static readonly (string, string[]) Logs = K("Logs", "log", "dmp", "etl");
    static readonly (string, string[]) Contact = K("Contacts & calendars", "vcf", "ics");
    static readonly (string, string[]) Exe = K("Programs & scripts", "exe", "msi", "bat", "cmd", "ps1", "py", "sh", "jar", "vbs");
    static readonly (string, string[]) Vm = K("Virtual machines", "vhd", "vhdx", "vmdk", "vdi", "qcow2", "ova", "pvm");
    static readonly (string, string[]) Backup = K("Backups", "bak", "backup", "old", "tmp");
    static readonly (string, string[]) Midi = K("Music projects", "als", "flp", "mid", "midi", "band", "logicx");
    static readonly (string, string[]) VideoProj = K("Video projects", "prproj", "aep", "drp", "veg", "fcpbundle");
    static readonly (string, string[]) Cert = K("Keys & certificates", "pem", "cer", "crt", "p12", "pfx", "key", "pub");

    static readonly Dictionary<string, (string, string[])> KindMap = new()
    {
        ["rom"] = Rom, ["roms"] = Rom, ["iso"] = Rom, ["saves"] = Save, ["savefile"] = Save,
        ["comic"] = Comic, ["comics"] = Comic, ["magazine"] = Comic, ["magazines"] = Comic, ["cbz"] = Comic, ["cbr"] = Comic,
        ["ebook"] = Book, ["ebooks"] = Book, ["epub"] = Book, ["kindle"] = Book,
        ["docx"] = Word, ["pages"] = Word, ["worddoc"] = Word,
        ["xls"] = Excel, ["csv"] = Excel, ["numbers"] = Excel, ["spreadsheets"] = Excel,
        ["pptx"] = Ppt, ["slideshow"] = Ppt,
        ["photoshop"] = Design, ["psd"] = Design, ["illustrator"] = Design, ["sketch"] = Design, ["figma"] = Design, ["svg"] = Design,
        ["raw"] = Raw, ["dng"] = Raw, ["gif"] = Gifs, ["gifs"] = Gifs, ["meme"] = Gifs, ["3d"] = Model3d, ["stl"] = Model3d,
        ["subtitle"] = Sub, ["subtitles"] = Sub, ["srt"] = Sub, ["captions"] = Sub, ["torrent"] = Torrent, ["torrents"] = Torrent,
        ["webpage"] = Web, ["html"] = Web, ["markdown"] = Md, ["md"] = Md, ["txt"] = Md,
        ["json"] = Data, ["sqlite"] = Data, ["xml"] = Data, ["yaml"] = Data, ["log"] = Logs, ["logs"] = Logs,
        ["contact"] = Contact, ["contacts"] = Contact, ["vcard"] = Contact, ["ics"] = Contact, ["exe"] = Exe,
        ["vm"] = Vm, ["vms"] = Vm, ["hyperv"] = Vm, ["midi"] = Midi, ["ableton"] = Midi, ["fl"] = Midi,
        ["premiere"] = VideoProj, ["davinci"] = VideoProj, ["vegas"] = VideoProj,
        ["certificate"] = Cert, ["certificates"] = Cert, ["ssh"] = Cert, ["cert"] = Cert, ["backup"] = Backup, ["backups"] = Backup,
        ["pdf"] = Pdf, ["image"] = Img, ["photo"] = Img, ["picture"] = Img, ["pic"] = Img, ["img"] = Img, ["jpg"] = Img, ["png"] = Img,
        ["screenshot"] = Shot, ["screengrab"] = Shot,
        ["video"] = Vid, ["movie"] = Vid, ["clip"] = Vid, ["recording"] = Vid,
        ["audio"] = Aud, ["music"] = Aud, ["song"] = Aud, ["mp3"] = Aud, ["podcast"] = Aud,
        ["doc"] = Doc, ["document"] = Doc, ["word"] = Doc, ["note"] = Doc,
        ["spreadsheet"] = Sheet, ["excel"] = Sheet, ["sheet"] = Sheet, ["xlsx"] = Sheet,
        ["presentation"] = Deck, ["slide"] = Deck, ["deck"] = Deck, ["powerpoint"] = Deck, ["ppt"] = Deck,
        ["app"] = App, ["application"] = App, ["program"] = App,
        ["code"] = Code, ["script"] = Code, ["source"] = Code,
        ["archive"] = Arch, ["zip"] = Arch, ["installer"] = Inst, ["msi"] = Inst, ["setup"] = Inst,
        ["email"] = Mail, ["mail"] = Mail, ["font"] = Font,
    };

    static readonly Dictionary<string, string> Places = new()
    {
        ["downloads"] = "Downloads", ["download"] = "Downloads", ["desktop"] = "Desktop", ["documents"] = "Documents",
        ["projects"] = "Projects", ["pictures"] = "Pictures", ["photos"] = "Pictures", ["videos"] = "Videos", ["movies"] = "Videos",
        ["music"] = "Music", ["home"] = "", ["onedrive"] = "OneDrive",
    };

    static readonly string[] Months = { "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december" };

    static readonly Dictionary<string, string> Units = new()
    {
        ["day"] = "d", ["days"] = "d", ["week"] = "w", ["weeks"] = "w", ["month"] = "m", ["months"] = "m",
        ["year"] = "y", ["years"] = "y", ["hour"] = "h", ["hours"] = "h",
    };

    static int? MonthIndex(string w) => w.Length >= 3 ? Array.FindIndex(Months, m => m.StartsWith(w)) is var i && i >= 0 ? i : null : null;

    static (string, string[])? Kind(string w)
    {
        if (KindMap.TryGetValue(w, out var k)) return k;
        if (w.EndsWith("es") && KindMap.TryGetValue(w[..^2], out k)) return k;
        if (w.EndsWith('s') && KindMap.TryGetValue(w[..^1], out k)) return k;
        return null;
    }

    static bool IsTimeWord(string w) => new[] { "today", "yesterday", "this", "last", "past", "recent", "recently" }.Contains(w)
                                         || MonthIndex(w) != null || (int.TryParse(w, out var y) && y >= 1990 && y <= 2100);

    static DateTime Add(DateTime d, string u, int n) => u switch
    {
        "h" => d.AddHours(n), "d" => d.AddDays(n), "w" => d.AddDays(7 * n), "m" => d.AddMonths(n), _ => d.AddYears(n),
    };

    static (DateTime start, DateTime end) Interval(DateTime d, string u) => u switch
    {
        "h" => (d.Date.AddHours(d.Hour), d.Date.AddHours(d.Hour + 1)),
        "d" => (d.Date, d.Date.AddDays(1)),
        "w" => (d.Date.AddDays(-(int)d.DayOfWeek), d.Date.AddDays(7 - (int)d.DayOfWeek)),
        "m" => (new DateTime(d.Year, d.Month, 1), new DateTime(d.Year, d.Month, 1).AddMonths(1)),
        _ => (new DateTime(d.Year, 1, 1), new DateTime(d.Year + 1, 1, 1)),
    };

    public static SmartQuery Parse(string raw)
    {
        var q = new SmartQuery();
        var trimmed = raw.Trim();
        var now = DateTime.Now;
        if (Regex.IsMatch(trimmed, @"^[\d\.\s\+\-\*/\(\)\^%×÷,]+$") && trimmed.IndexOfAny("+-*/^×÷%".ToCharArray()) >= 0 && trimmed.Any(char.IsDigit))
            q.Math = trimmed;

        var s = raw;
        foreach (Match m in Regex.Matches(s, "\"([^\"]+)\"")) q.Phrases.Add(m.Groups[1].Value);
        s = Regex.Replace(s, "\"([^\"]+)\"", " ").ToLowerInvariant();

        if (q.Math == null)
        {
            var m = Regex.Match(s, @"(>|<|over|under|above|below|bigger than|larger than|smaller than|less than|more than)?\s*(\d+(?:\.\d+)?)\s*(kb|mb|gb|tb)\b");
            if (m.Success)
            {
                var cmp = m.Groups[1].Value;
                var num = double.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture);
                var mult = m.Groups[3].Value switch { "kb" => 1e3, "mb" => 1e6, "gb" => 1e9, _ => 1e12 };
                var bytes = (long)(num * mult);
                if (new[] { "<", "under", "below", "smaller than", "less than" }.Contains(cmp)) { q.MaxSize = bytes; q.SizeLabel = "under " + Fmt.Bytes(bytes); }
                else { q.MinSize = bytes; q.SizeLabel = "over " + Fmt.Bytes(bytes); }
                s = s.Remove(m.Index, m.Length).Insert(m.Index, " ");
            }
        }

        var words = s.Split(new[] { ' ', '\t', ',' }, StringSplitOptions.RemoveEmptyEntries);
        string? W(int k) => k < words.Length ? words[k] : null;
        var i = 0;
        while (i < words.Length)
        {
            var w = words[i];
            var next = W(i + 1);
            if (w == "today") { q.After = now.Date; q.DateLabel = "today"; i++; continue; }
            if (w == "yesterday") { q.After = now.Date.AddDays(-1); q.Before = now.Date; q.DateLabel = "yesterday"; i++; continue; }
            if (new[] { "largest", "biggest", "heaviest", "fattest" }.Contains(w)) { q.Order = "size-desc"; i++; continue; }
            if (new[] { "smallest", "tiniest", "lightest" }.Contains(w)) { q.Order = "size-asc"; i++; continue; }
            if (w is "newest" or "latest" || (w == "most" && next == "recent")) { q.Order = "date-desc"; i += w == "most" ? 2 : 1; continue; }
            if (w == "oldest") { q.Order = "date-asc"; i++; continue; }
            if (w is "recent" or "recently" or "new") { q.After = now.AddDays(-7); q.DateLabel = "in the last 7 days"; i++; continue; }
            if (w is "this" or "last" or "past" && next != null && Units.TryGetValue(next, out var unit))
            {
                if (w == "this") { q.After = Interval(now, unit).start; q.DateLabel = "this " + next; }
                else if (w == "last" && unit != "d" && unit != "h") { var iv = Interval(Add(now, unit, -1), unit); q.After = iv.start; q.Before = iv.end; q.DateLabel = "last " + next; }
                else { q.After = Add(now, unit, -1); q.DateLabel = "in the past " + next; }
                i += 2; continue;
            }
            if (w is "last" or "past" && int.TryParse(next, out var nn) && W(i + 2) is string u2 && Units.TryGetValue(u2, out var unit2))
            {
                q.After = Add(now, unit2, -nn); q.DateLabel = $"in the last {nn} {u2}"; i += 3; continue;
            }
            if (int.TryParse(w, out var n3) && next != null && Units.TryGetValue(next, out var unit3) && W(i + 2) == "ago")
            {
                var iv = Interval(Add(now, unit3, -n3), unit3 == "h" ? "h" : "d");
                q.After = iv.start; q.Before = iv.end; q.DateLabel = $"{n3} {next} ago"; i += 3; continue;
            }
            if (MonthIndex(w) is int mi && (w != "may" || (i > 0 && new[] { "in", "from", "during" }.Contains(words[i - 1]))))
            {
                var start = new DateTime(now.Year, mi + 1, 1);
                if (start > now) start = start.AddYears(-1);
                q.After = start; q.Before = start.AddMonths(1); q.DateLabel = start.ToString("MMMM yyyy");
                i++; continue;
            }
            if (w is "in" or "from" or "during" && int.TryParse(next, out var y) && y >= 1990 && y <= 2100)
            {
                q.After = new DateTime(y, 1, 1); q.Before = new DateTime(y + 1, 1, 1); q.DateLabel = $"in {y}"; i += 2; continue;
            }
            if (w is "opened" or "used" or "viewed" or "launched") { q.DateField = "accessed"; q.DateVerb = "opened"; i++; continue; }
            if (w is "created" or "made" or "added") { q.DateField = "created"; q.DateVerb = "created"; i++; continue; }
            if (w is "modified" or "edited" or "changed" or "saved" or "updated") { i++; continue; }
            if (w is "big" or "large" or "heavy") { q.MinSize = 100_000_000; q.SizeLabel = "over 100 MB"; i++; continue; }
            if (w is "huge" or "giant" or "massive") { q.MinSize = 1_000_000_000; q.SizeLabel = "over 1 GB"; i++; continue; }
            if (w is "small" or "tiny") { q.MaxSize = 1_000_000; q.SizeLabel = "under 1 MB"; i++; continue; }
            if (w is "in" or "inside" or "under" && next != null && Places.TryGetValue(next, out var place))
            {
                q.Scope = place.Length == 0 ? Platform.Home : Path.Combine(Platform.Home, place);
                q.ScopeLabel = place.Length == 0 ? "Home" : place; i += 2; continue;
            }
            if (q.Scope == null && Places.TryGetValue(w, out var p2) && p2.Length > 0)
            {
                q.Scope = Path.Combine(Platform.Home, p2); q.ScopeLabel = p2; i++; continue;
            }
            if (w == "from" && next != null && !IsTimeWord(next) && !Places.ContainsKey(next)) { q.From = next; i += 2; continue; }
            if (w.StartsWith('.') && w.Length >= 2 && w.Length <= 9 && w[1..].All(char.IsLetterOrDigit)) { q.Exts.Add(w[1..]); i++; continue; }
            if (w.StartsWith("ext:") && w.Length > 4) { q.Exts.Add(w[4..]); i++; continue; }
            if (w is "folder" or "folders" or "directory" or "directories" or "dir") { q.Folders = true; i++; continue; }
            if (Kind(w) is var (label, exts))
            {
                if (q.Kinds.All(k => k.label != label)) q.Kinds.Add((label, exts));
                if (label == "Screenshots" && q.Terms.All(t => t != "screenshot")) q.Terms.Add("screenshot");
                i++; continue;
            }
            if (Stop.Contains(w) || q.Math != null) { i++; continue; }
            q.Terms.Add(w);
            i++;
        }
        return q;
    }
}

public static class Calc
{
    public static double? Evaluate(string input)
    {
        var chars = input.Replace("×", "*").Replace("÷", "/").Replace(",", "").Where(c => !char.IsWhiteSpace(c)).ToArray();
        var i = 0;
        char? Peek() => i < chars.Length ? chars[i] : null;
        double? Number()
        {
            var j = i;
            while (j < chars.Length && (char.IsDigit(chars[j]) || chars[j] == '.')) j++;
            if (j == i || !double.TryParse(new string(chars, i, j - i), NumberStyles.Float, CultureInfo.InvariantCulture, out var v)) return null;
            i = j; return v;
        }
        double Percent(double v) { if (Peek() == '%') { i++; return v / 100; } return v; }
        double? Factor()
        {
            if (Peek() == '-') { i++; return -Factor(); }
            if (Peek() == '(') { i++; var v = Expr(); if (v == null || Peek() != ')') return null; i++; return Percent(v.Value); }
            return Number() is double n ? Percent(n) : null;
        }
        double? Power()
        {
            var b = Factor(); if (b == null) return null;
            if (Peek() == '^') { i++; var e = Power(); if (e == null) return null; return System.Math.Pow(b.Value, e.Value); }
            return b;
        }
        double? Term()
        {
            var v = Power(); if (v == null) return null;
            while (Peek() is '*' or '/') { var c = chars[i++]; var r = Power(); if (r == null) return null; v = c == '*' ? v * r : v / r; }
            return v;
        }
        double? Expr()
        {
            var v = Term(); if (v == null) return null;
            while (Peek() is '+' or '-') { var c = chars[i++]; var r = Term(); if (r == null) return null; v = c == '+' ? v + r : v - r; }
            return v;
        }
        var result = Expr();
        return result != null && i == chars.Length && double.IsFinite(result.Value) ? result : null;
    }
}
