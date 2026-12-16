using System.Diagnostics;

namespace Triage;

public sealed record SearchHit(string Name, string Path, long Size, double Modified, double? Used, bool Dir);

/// Finds files the fast way (the Windows Search index, like Spotlight on the Mac), falling back to a quick walk
/// of the folders when the index is off or doesn't cover the place asked about.
public static class FileSearch
{
    static readonly string[] Junk =
    {
        @"\AppData\Local\Temp\", @"\node_modules\", @"\.git\", @"\AppData\Local\Packages\", @"\AppData\Local\Microsoft\",
        @"\$Recycle.Bin\", @"\AppData\Roaming\Microsoft\", @"\obj\", @"\bin\Debug\", @"\.vs\",
    };

    public static List<SearchHit> Run(SmartQuery q, int limit, CancellationToken ct = default)
    {
        List<SearchHit> hits;
        try { hits = Platform.Win ? (Indexed(q, limit * 6) ?? Walk(q, limit * 6, ct)) : Walk(q, limit * 6, ct); }
        catch { hits = Walk(q, limit * 6, ct); }
        hits = hits.Where(h => !h.Path.Split('\\', '/').Any(p => p.StartsWith('.')) && !Junk.Any(j => h.Path.Contains(j, StringComparison.OrdinalIgnoreCase))).ToList();
        hits = q.Order switch
        {
            "size-desc" => hits.OrderByDescending(h => h.Size).ToList(),
            "size-asc" => hits.OrderBy(h => h.Size).ToList(),
            "date-asc" => hits.OrderBy(h => h.Used ?? h.Modified).ToList(),
            _ => hits.OrderByDescending(h => h.Used ?? h.Modified).ToList(),
        };
        return hits.Take(limit).ToList();
    }

    // MARK: Windows Search (SystemIndex over OLE DB)

    static List<SearchHit>? Indexed(SmartQuery q, int limit)
    {
        var scope = q.Scope ?? Platform.Home;
        var where = new List<string> { $"SCOPE='file:{Esc(scope)}'" };
        foreach (var t in q.Terms) where.Add($"(System.FileName LIKE '%{Esc(t)}%' OR CONTAINS(System.ItemNameDisplay, '\"{Esc(t)}*\"'))");
        foreach (var p in q.Phrases) where.Add($"(System.FileName LIKE '%{Esc(p)}%' OR CONTAINS('\"{Esc(p)}\"'))");
        var exts = q.AllowedExts;
        if (exts.Count > 0) where.Add("(" + string.Join(" OR ", exts.Select(e => $"System.FileExtension = '.{Esc(e)}'")) + ")");
        if (q.Folders) where.Add("System.Kind = 'folder'");
        else if (exts.Count > 0 || q.MinSize != null) where.Add("System.Kind <> 'folder'");
        if (q.MinSize is long mn) where.Add($"System.Size >= {mn}");
        if (q.MaxSize is long mx) where.Add($"System.Size <= {mx}");
        var field = q.DateField switch { "created" => "System.DateCreated", "accessed" => "System.DateAccessed", _ => "System.DateModified" };
        if (q.After is DateTime a) where.Add($"{field} >= '{a.ToUniversalTime():yyyy-MM-dd HH:mm:ss}'");
        if (q.Before is DateTime b) where.Add($"{field} < '{b.ToUniversalTime():yyyy-MM-dd HH:mm:ss}'");
        if (q.From != null) where.Add($"(System.Link.TargetUrl LIKE '%{Esc(q.From)}%' OR System.ItemUrl LIKE '%{Esc(q.From)}%')");
        var order = q.Order switch { "size-desc" => "System.Size DESC", "size-asc" => "System.Size ASC", "date-asc" => field + " ASC", _ => field + " DESC" };
        var sql = $"SELECT TOP {limit} System.ItemPathDisplay, System.ItemNameDisplay, System.Size, System.DateModified, System.DateAccessed, System.Kind " +
                  $"FROM SystemIndex WHERE {string.Join(" AND ", where)} ORDER BY {order}";
        var type = Type.GetTypeFromProgID("ADODB.Connection");
        if (type == null) return null;
        dynamic conn = Activator.CreateInstance(type)!;
        try
        {
            conn.Open("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';");
            dynamic rs = conn.Execute(sql);
            var r = new List<SearchHit>();
            while (!(bool)rs.EOF)
            {
                string path = rs.Fields.Item(0).Value?.ToString() ?? "";
                if (path.Length > 0)
                {
                    string name = rs.Fields.Item(1).Value?.ToString() ?? System.IO.Path.GetFileName(path);
                    var sizeObj = rs.Fields.Item(2).Value;
                    long size = sizeObj == null || sizeObj is DBNull ? 0 : Convert.ToInt64(sizeObj);
                    var mod = rs.Fields.Item(3).Value is DateTime md ? Time.Of(md) : 0;
                    double? used = rs.Fields.Item(4).Value is DateTime ad ? Time.Of(ad) : null;
                    var kind = rs.Fields.Item(5).Value;
                    var dir = kind is string[] ks ? ks.Contains("folder") : kind?.ToString()?.Contains("folder") == true;
                    r.Add(new SearchHit(name, path, size, mod, q.DateField == "accessed" ? used : null, dir));
                }
                rs.MoveNext();
            }
            rs.Close();
            // an empty answer from an index that doesn't cover this place isn't the truth: walk instead
            return r.Count == 0 && !Covered(scope) ? null : r;
        }
        catch { return null; }
        finally { try { conn.Close(); } catch { } }
    }

    static bool Covered(string scope) =>
        scope.StartsWith(Platform.Home, StringComparison.OrdinalIgnoreCase) && !scope.Contains(@"\AppData", StringComparison.OrdinalIgnoreCase);

    static string Esc(string s) => s.Replace("'", "''");

    // MARK: Walking (no index): breadth first, newest places first, six seconds at most

    static List<SearchHit> Walk(SmartQuery q, int limit, CancellationToken ct)
    {
        var root = q.Scope ?? Platform.Home;
        var exts = q.AllowedExts;
        var sw = Stopwatch.StartNew();
        var r = new List<SearchHit>();
        var queue = new Queue<string>();
        queue.Enqueue(root);
        var words = q.Terms.Concat(q.Phrases).Select(t => t.ToLowerInvariant()).ToList();
        while (queue.Count > 0 && sw.ElapsedMilliseconds < 6000 && r.Count < limit * 4 && !ct.IsCancellationRequested)
        {
            var dir = queue.Dequeue();
            DirectoryInfo di;
            try { di = new DirectoryInfo(dir); } catch { continue; }
            IEnumerable<FileSystemInfo> items;
            try { items = di.EnumerateFileSystemInfos(); } catch { continue; }
            foreach (var it in items)
            {
                if (it.Name.StartsWith('.') || (it.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0) continue;
                var isDir = (it.Attributes & FileAttributes.Directory) != 0;
                if (isDir && (it.Attributes & FileAttributes.ReparsePoint) == 0 && !Junk.Any(j => (it.FullName + "\\").Contains(j, StringComparison.OrdinalIgnoreCase)))
                    queue.Enqueue(it.FullName);
                if (q.Folders != isDir && (q.Folders || exts.Count > 0 || q.MinSize != null)) continue;
                var name = it.Name.ToLowerInvariant();
                if (words.Any(w => !name.Contains(w))) continue;
                if (exts.Count > 0 && !exts.Contains(System.IO.Path.GetExtension(it.Name).TrimStart('.'))) continue;
                long size = it is FileInfo fi ? fi.Length : 0;
                if (q.MinSize is long mn && size < mn) continue;
                if (q.MaxSize is long mx && size > mx) continue;
                var date = q.DateField switch { "created" => it.CreationTime, "accessed" => it.LastAccessTime, _ => it.LastWriteTime };
                if (q.After is DateTime a && date < a) continue;
                if (q.Before is DateTime b && date >= b) continue;
                if (!q.HasCriteria) continue;
                r.Add(new SearchHit(it.Name, it.FullName, size, Time.Of(it.LastWriteTime), q.DateField == "accessed" ? Time.Of(it.LastAccessTime) : null, isDir));
            }
        }
        return r;
    }
}
