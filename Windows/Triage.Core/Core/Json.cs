using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage;

/// The phone speaks loose JSON (whatever JSONSerialization makes). Replies are built as plain dictionaries.
public static class Json
{
    public static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = false,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        PropertyNameCaseInsensitive = true,
        NumberHandling = System.Text.Json.Serialization.JsonNumberHandling.AllowNamedFloatingPointLiterals,
    };

    public static byte[] Bytes(object o) => JsonSerializer.SerializeToUtf8Bytes(Safe(o), Options);

    /// NaN/Infinity aren't JSON: scrub them (the Swift side does the same).
    public static object? Safe(object? v) => v switch
    {
        double d => double.IsFinite(d) ? d : 0.0,
        float f => float.IsFinite(f) ? (double)f : 0.0,
        IDictionary<string, object?> m => m.ToDictionary(k => k.Key, k => Safe(k.Value)),
        string s => s,
        System.Collections.IEnumerable e => e.Cast<object?>().Select(Safe).ToList(),
        _ => v,
    };

    public static JsonObject? Parse(ReadOnlySpan<byte> data)
    {
        try { return JsonNode.Parse(data) as JsonObject; } catch { return null; }
    }
}

/// Reading what the phone sent, forgivingly (numbers can arrive as ints or doubles, bools as 0/1).
public static class Args
{
    public static string? Str(this JsonObject? o, string k)
    {
        var n = o?[k];
        if (n is JsonValue v)
        {
            if (v.TryGetValue<string>(out var s)) return s;
            return v.ToJsonString().Trim('"');
        }
        return null;
    }

    public static double? Dbl(this JsonObject? o, string k)
    {
        if (o?[k] is JsonValue v)
        {
            if (v.TryGetValue<double>(out var d)) return d;
            if (v.TryGetValue<long>(out var l)) return l;
            if (v.TryGetValue<bool>(out var b)) return b ? 1 : 0;
            if (v.TryGetValue<string>(out var s) && double.TryParse(s, System.Globalization.CultureInfo.InvariantCulture, out var p)) return p;
        }
        return null;
    }

    public static int? Int(this JsonObject? o, string k) => o.Dbl(k) is double d ? (int)Math.Round(d) : null;
    public static long? Long(this JsonObject? o, string k) => o.Dbl(k) is double d ? (long)Math.Round(d) : null;

    public static bool? Bool(this JsonObject? o, string k)
    {
        if (o?[k] is JsonValue v)
        {
            if (v.TryGetValue<bool>(out var b)) return b;
            if (v.TryGetValue<double>(out var d)) return d != 0;
            if (v.TryGetValue<long>(out var l)) return l != 0;
        }
        return null;
    }

    public static List<string> Strs(this JsonObject? o, string k)
    {
        var r = new List<string>();
        if (o?[k] is JsonArray a) foreach (var n in a) if (n is JsonValue v && v.TryGetValue<string>(out var s)) r.Add(s);
        return r;
    }

    public static JsonObject? Obj(this JsonObject? o, string k) => o?[k] as JsonObject;
    public static JsonArray? Arr(this JsonObject? o, string k) => o?[k] as JsonArray;
}

/// A reply body. Dictionary<string, object?> serializes the way the phone expects.
public class D : Dictionary<string, object?>
{
    public D() { }
    public D(IDictionary<string, object?> src) : base(src) { }
}

public sealed class RemoteError : Exception
{
    public RemoteError(string m) : base(m) { }
}

public static class Time
{
    public static double Now => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;
    public static double Of(DateTime d) => new DateTimeOffset(d.ToUniversalTime()).ToUnixTimeMilliseconds() / 1000.0;
    public static DateTime From(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).LocalDateTime;
}
