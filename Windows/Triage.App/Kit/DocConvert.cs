using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Xml.Linq;
using PdfSharp.Drawing;
using Triage.Core;
using Triage.Core.Remote;
using WinPdf = Windows.Data.Pdf;

namespace Triage.App;

/// PDFs and documents: the Mac's Converter families, done with what Windows has.
/// Word does the work when it's installed (best fidelity); otherwise Triage reads and writes the formats itself.
public static class DocConvert
{
    // the in-between shape every format goes through
    public sealed class Span { public string Text = ""; public bool B, I, Mono; public double? Size; }
    public sealed class Para { public int Level; public bool Bullet, PageBreak; public List<Span> Spans = new(); public string Plain => string.Concat(Spans.Select(s => s.Text)); }

    public static void Install() => Converter.ConvertDocument = Convert;

    static readonly string[] WordIn = { "doc", "docx", "rtf", "odt", "html", "htm", "txt" };

    public static List<string> Convert(string src, string ext, string outDir, double quality)
    {
        var inExt = Path.GetExtension(src).TrimStart('.').ToLowerInvariant();
        var dest = RemoteApi.UniquePath(Path.Combine(outDir, Path.GetFileNameWithoutExtension(src) + "." + ext));
        var fam = Converter.FamilyOf(src);

        if (fam == "image")
        {
            if (ext == "pdf") { ImageToPdf(src, dest); return new() { dest }; }
            File.WriteAllText(dest, Ocr(LoadImage(src)), new UTF8Encoding(false));
            return new() { dest };
        }
        if (fam == "pdf" && ext is "png" or "jpg" or "tiff") return PdfToImages(src, ext, outDir, quality);

        // Word gives the truest result for Office-style documents
        if (WordIn.Contains(inExt) && ext is "pdf" or "docx" or "doc" or "rtf" or "odt" or "html" or "txt" && Word(src, ext, dest)) return new() { dest };
        if (inExt == "doc" && Office(src, ext, dest)) return new() { dest };

        var doc = Read(src, inExt);
        Write(doc, ext, dest);
        return new() { dest };
    }

    // MARK: reading

    static List<Para> Read(string src, string ext) => ext switch
    {
        "pdf" => ReadPdf(src),
        "md" or "markdown" => ReadMarkdown(File.ReadAllText(src)),
        "html" or "htm" => ReadHtml(File.ReadAllText(src)),
        "rtf" => Sta(() => ReadFlow(File.ReadAllBytes(src), DataFormats.Rtf)),
        "docx" => ReadDocx(src),
        "odt" => ReadOdt(src),
        "doc" => throw new RemoteError("Old .doc files need Word or LibreOffice installed to open"),
        _ => ReadText(File.ReadAllText(src)),
    };

    static List<Para> ReadText(string s) =>
        s.Replace("\r\n", "\n").Split('\n').Select(l => new Para { Spans = { new Span { Text = l.Replace("\f", "") } }, PageBreak = l.Contains('\f') }).ToList();

    static readonly Regex Inline = new(@"(\*\*|__)(.+?)\1|(\*|_)(.+?)\3|`([^`]+)`", RegexOptions.Compiled);

    static List<Span> InlineMd(string s)
    {
        var l = new List<Span>(); var at = 0;
        foreach (Match m in Inline.Matches(s))
        {
            if (m.Index > at) l.Add(new Span { Text = s[at..m.Index] });
            if (m.Groups[2].Success) l.Add(new Span { Text = m.Groups[2].Value, B = true });
            else if (m.Groups[4].Success) l.Add(new Span { Text = m.Groups[4].Value, I = true });
            else l.Add(new Span { Text = m.Groups[5].Value, Mono = true });
            at = m.Index + m.Length;
        }
        if (at < s.Length) l.Add(new Span { Text = s[at..] });
        return l;
    }

    static List<Para> ReadMarkdown(string s)
    {
        var list = new List<Para>();
        var code = false;
        foreach (var raw in s.Replace("\r\n", "\n").Split('\n'))
        {
            if (raw.TrimStart().StartsWith("```")) { code = !code; continue; }
            if (code) { list.Add(new Para { Spans = { new Span { Text = raw, Mono = true } } }); continue; }
            var line = raw.TrimEnd();
            var h = Regex.Match(line, @"^(#{1,6})\s+(.*)$");
            var b = Regex.Match(line, @"^\s*([-*+]|\d+[.)])\s+(.*)$");
            if (h.Success) list.Add(new Para { Level = Math.Min(3, h.Groups[1].Length), Spans = InlineMd(h.Groups[2].Value) });
            else if (b.Success) list.Add(new Para { Bullet = true, Spans = InlineMd(b.Groups[2].Value) });
            else if (Regex.IsMatch(line, @"^\s*(---|\*\*\*)\s*$")) list.Add(new Para());
            else list.Add(new Para { Spans = InlineMd(line) });
        }
        return list;
    }

    static List<Para> ReadHtml(string html)
    {
        html = Regex.Replace(html, @"<(script|style|head)[^>]*>.*?</\1>", "", RegexOptions.Singleline | RegexOptions.IgnoreCase);
        var list = new List<Para>();
        var cur = new Para();
        bool b = false, i = false, mono = false;
        void Flush() { if (cur.Spans.Any(x => x.Text.Trim().Length > 0) || cur.Level > 0) list.Add(cur); cur = new Para(); }
        foreach (Match m in Regex.Matches(html, @"<(/?)([a-zA-Z0-9]+)[^>]*>|([^<]+)"))
        {
            if (m.Groups[3].Success)
            {
                var t = Regex.Replace(WebUtility.HtmlDecode(m.Groups[3].Value), @"\s+", " ");
                if (t.Length > 0) cur.Spans.Add(new Span { Text = t, B = b, I = i, Mono = mono });
                continue;
            }
            var close = m.Groups[1].Value == "/"; var tag = m.Groups[2].Value.ToLowerInvariant();
            switch (tag)
            {
                case "b" or "strong": b = !close; break;
                case "i" or "em": i = !close; break;
                case "code" or "pre": mono = !close; break;
                case "h1" or "h2" or "h3" or "h4" or "h5" or "h6": Flush(); if (!close) cur.Level = Math.Min(3, tag[1] - '0'); break;
                case "li": Flush(); if (!close) cur.Bullet = true; break;
                case "p" or "div" or "br" or "tr" or "ul" or "ol" or "table" or "blockquote" or "section" or "article": Flush(); break;
            }
        }
        Flush();
        foreach (var p in list) if (p.Spans.Count > 0) p.Spans[0].Text = p.Spans[0].Text.TrimStart();
        return list;
    }

    static List<Para> ReadFlow(byte[] data, string format)
    {
        var fd = new FlowDocument();
        new TextRange(fd.ContentStart, fd.ContentEnd).Load(new MemoryStream(data), format);
        var list = new List<Para>();
        void Walk(IEnumerable<Block> blocks, bool bullet)
        {
            foreach (var bl in blocks)
            {
                if (bl is Paragraph p)
                {
                    var para = new Para { Bullet = bullet };
                    foreach (var inl in Inlines(p.Inlines))
                        if (inl is Run r)
                            para.Spans.Add(new Span { Text = r.Text, B = r.FontWeight >= FontWeights.SemiBold, I = r.FontStyle == FontStyles.Italic, Size = r.FontSize * 0.75, Mono = r.FontFamily.Source.Contains("Courier") || r.FontFamily.Source.Contains("Consolas") });
                        else if (inl is LineBreak) para.Spans.Add(new Span { Text = " " });
                    var sizes = para.Spans.Where(s => s.Text.Trim().Length > 0).Select(s => s.Size ?? 12).ToList();
                    if (sizes.Count > 0 && sizes.Min() >= 17) para.Level = sizes.Min() >= 22 ? 1 : 2;
                    list.Add(para);
                }
                else if (bl is List l) foreach (var li in l.ListItems) Walk(li.Blocks, true);
                else if (bl is Section s) Walk(s.Blocks, bullet);
                else if (bl is System.Windows.Documents.Table t) foreach (var g in t.RowGroups) foreach (var row in g.Rows)
                    list.Add(new Para { Spans = { new Span { Text = string.Join("\t", row.Cells.Select(c => new TextRange(c.ContentStart, c.ContentEnd).Text.Trim())) } } });
            }
        }
        Walk(fd.Blocks, false);
        return list;
    }

    static IEnumerable<Inline> Inlines(InlineCollection c)
    {
        foreach (var i in c)
            if (i is System.Windows.Documents.Span s) { foreach (var x in Inlines(s.Inlines)) yield return x; }
            else yield return i;
    }

    static readonly XNamespace Wn = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";

    static List<Para> ReadDocx(string src)
    {
        using var zip = ZipFile.OpenRead(src);
        var entry = zip.GetEntry("word/document.xml") ?? throw new RemoteError("This isn't a Word document");
        XDocument x; using (var st = entry.Open()) x = XDocument.Load(st);
        var list = new List<Para>();
        bool On(XElement? e) => e != null && (string?)e.Attribute(Wn + "val") is null or "1" or "true" or "on";
        foreach (var p in x.Descendants(Wn + "p"))
        {
            var para = new Para();
            var style = (string?)p.Element(Wn + "pPr")?.Element(Wn + "pStyle")?.Attribute(Wn + "val") ?? "";
            var hm = Regex.Match(style, @"(?i)heading\s*(\d)");
            if (hm.Success) para.Level = Math.Min(3, int.Parse(hm.Groups[1].Value));
            else if (style.Equals("Title", StringComparison.OrdinalIgnoreCase)) para.Level = 1;
            para.Bullet = p.Element(Wn + "pPr")?.Element(Wn + "numPr") != null || style.Contains("List", StringComparison.OrdinalIgnoreCase);
            foreach (var r in p.Descendants(Wn + "r"))
            {
                var rp = r.Element(Wn + "rPr");
                var size = (string?)rp?.Element(Wn + "sz")?.Attribute(Wn + "val");
                var sb = new StringBuilder();
                foreach (var e in r.Elements())
                {
                    if (e.Name == Wn + "t") sb.Append(e.Value);
                    else if (e.Name == Wn + "tab") sb.Append('\t');
                    else if (e.Name == Wn + "br") { if ((string?)e.Attribute(Wn + "type") == "page") para.PageBreak = true; else sb.Append(' '); }
                }
                if (sb.Length == 0) continue;
                para.Spans.Add(new Span
                {
                    Text = sb.ToString(), B = On(rp?.Element(Wn + "b")), I = On(rp?.Element(Wn + "i")),
                    Size = int.TryParse(size, out var hp) ? hp / 2.0 : null,
                    Mono = ((string?)rp?.Element(Wn + "rFonts")?.Attribute(Wn + "ascii") ?? "").Contains("Courier") || ((string?)rp?.Element(Wn + "rFonts")?.Attribute(Wn + "ascii") ?? "").Contains("Consolas"),
                });
            }
            list.Add(para);
        }
        return list;
    }

    static readonly XNamespace On_ = "urn:oasis:names:tc:opendocument:xmlns:office:1.0", Tx = "urn:oasis:names:tc:opendocument:xmlns:text:1.0",
        St = "urn:oasis:names:tc:opendocument:xmlns:style:1.0", Fo = "urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0";

    static List<Para> ReadOdt(string src)
    {
        using var zip = ZipFile.OpenRead(src);
        XDocument x; using (var st = (zip.GetEntry("content.xml") ?? throw new RemoteError("This isn't an OpenDocument file")).Open()) x = XDocument.Load(st);
        var bold = new HashSet<string>(); var ital = new HashSet<string>();
        foreach (var s in x.Descendants(St + "style"))
        {
            var tp = s.Element(St + "text-properties"); var name = (string?)s.Attribute(St + "name") ?? "";
            if ((string?)tp?.Attribute(Fo + "font-weight") == "bold") bold.Add(name);
            if ((string?)tp?.Attribute(Fo + "font-style") == "italic") ital.Add(name);
        }
        var list = new List<Para>();
        var body = x.Descendants(On_ + "text").FirstOrDefault() ?? x.Root!;
        foreach (var p in body.Descendants().Where(e => e.Name == Tx + "p" || e.Name == Tx + "h"))
        {
            var para = new Para { Bullet = p.Ancestors(Tx + "list-item").Any() };
            if (p.Name == Tx + "h") para.Level = Math.Clamp((int?)p.Attribute(Tx + "outline-level") ?? 1, 1, 3);
            var ps = (string?)p.Attribute(Tx + "style-name") ?? "";
            foreach (var n in p.Nodes())
            {
                if (n is XText t) para.Spans.Add(new Span { Text = t.Value, B = bold.Contains(ps), I = ital.Contains(ps) });
                else if (n is XElement e)
                {
                    var sn = (string?)e.Attribute(Tx + "style-name") ?? ps;
                    var text = e.Name == Tx + "tab" ? "\t" : e.Name == Tx + "s" ? " " : e.Name == Tx + "line-break" ? " " : e.Value;
                    para.Spans.Add(new Span { Text = text, B = bold.Contains(sn), I = ital.Contains(sn) });
                }
            }
            list.Add(para);
        }
        return list;
    }

    /// Text from the PDF itself, laid back into lines and paragraphs; pages that are only pictures go through OCR.
    static List<Para> ReadPdf(string src)
    {
        var list = new List<Para>();
        using var pdf = UglyToad.PdfPig.PdfDocument.Open(src);
        var n = 0;
        foreach (var page in pdf.GetPages())
        {
            if (n++ > 0) list.Add(new Para { PageBreak = true });
            var words = page.GetWords().ToList();
            if (words.Sum(w => w.Text.Length) < 20)
            {
                try { list.AddRange(ReadText(Ocr(RenderPdfPage(src, page.Number - 1, 2)))); } catch { }
                continue;
            }
            // lines: words that share a baseline
            var lines = new List<List<UglyToad.PdfPig.Content.Word>>();
            foreach (var w in words.OrderByDescending(w => Math.Round(w.BoundingBox.Bottom, 1)).ThenBy(w => w.BoundingBox.Left))
            {
                var h = Math.Max(1, w.BoundingBox.Height);
                var line = lines.LastOrDefault(l => Math.Abs(l[0].BoundingBox.Bottom - w.BoundingBox.Bottom) < h * 0.5);
                if (line == null) lines.Add(new() { w }); else line.Add(w);
            }
            var sizes = words.Select(w => Math.Round(w.Letters.Count > 0 ? w.Letters[0].PointSize : 11)).ToList();
            var body = sizes.GroupBy(s => s).OrderByDescending(g => g.Count()).First().Key;
            Para? cur = null; double lastBottom = 0, lastH = 0;
            foreach (var line in lines)
            {
                line.Sort((a, b) => a.BoundingBox.Left.CompareTo(b.BoundingBox.Left));
                var size = line[0].Letters.Count > 0 ? line[0].Letters[0].PointSize : body;
                var level = size >= body * 1.6 ? 1 : size >= body * 1.3 ? 2 : size >= body * 1.12 && line.All(w => IsBold(w)) ? 3 : 0;
                var h = line.Max(w => w.BoundingBox.Height);
                var top = line.Max(w => w.BoundingBox.Top);
                var gap = cur == null ? 0 : lastBottom - top;
                var text0 = line[0].Text;
                var bullet = text0 is "•" or "◦" or "▪" or "-" or "–" or "*" || Regex.IsMatch(text0, @"^\d{1,2}[.)]$");
                if (cur == null || gap > Math.Max(h, lastH) * 0.9 || level != cur.Level || level > 0 || bullet)
                {
                    cur = new Para { Level = level, Bullet = bullet };
                    list.Add(cur);
                }
                else cur.Spans.Add(new Span { Text = " " });
                var first = true;
                foreach (var w in line)
                {
                    if (bullet && first) { first = false; continue; }
                    var bb = IsBold(w); var it = (w.FontName ?? "").Contains("Italic", StringComparison.OrdinalIgnoreCase) || (w.FontName ?? "").Contains("Oblique", StringComparison.OrdinalIgnoreCase);
                    var sz = w.Letters.Count > 0 ? w.Letters[0].PointSize : body;
                    var last = cur.Spans.LastOrDefault();
                    if (last != null && last.B == bb && last.I == it && Math.Abs((last.Size ?? sz) - sz) < 0.5 && !first) last.Text += " " + w.Text;
                    else cur.Spans.Add(new Span { Text = (first || cur.Spans.Count == 0 || cur.Spans[^1].Text == " " ? "" : " ") + w.Text, B = bb, I = it, Size = level == 0 ? null : sz });
                    first = false;
                }
                lastBottom = line.Min(w => w.BoundingBox.Bottom); lastH = h;
            }
        }
        // join words a hyphen split across lines
        foreach (var p in list) foreach (var s in p.Spans) s.Text = Regex.Replace(s.Text, @"(\w)- (\w)", "$1$2");
        return list;
    }

    static bool IsBold(UglyToad.PdfPig.Content.Word w) => Regex.IsMatch(w.FontName ?? "", "(?i)bold|black|heavy|semibold|demi");

    // MARK: writing

    static void Write(List<Para> doc, string ext, string dest)
    {
        switch (ext)
        {
            case "txt": File.WriteAllText(dest, string.Join("\r\n", doc.Select(p => (p.PageBreak ? "\f" : "") + (p.Bullet ? "• " : "") + p.Plain)), new UTF8Encoding(false)); break;
            case "html": File.WriteAllText(dest, Html(doc), new UTF8Encoding(false)); break;
            case "rtf": File.WriteAllText(dest, Rtf(doc), Encoding.ASCII); break;
            case "doc":
                // without Word, an RTF body: Word, LibreOffice and Pages all open it as a .doc
                var tmp = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N") + ".rtf");
                File.WriteAllText(tmp, Rtf(doc), Encoding.ASCII);
                if (!Word(tmp, "doc", dest) && !Office(tmp, "doc", dest)) File.Copy(tmp, dest, true);
                try { File.Delete(tmp); } catch { }
                break;
            case "docx": Docx(doc, dest); break;
            case "odt": Odt(doc, dest); break;
            case "pdf": Pdf(doc, dest); break;
            default: throw new RemoteError("Can't write " + ext.ToUpperInvariant());
        }
    }

    static string Esc(string s) => WebUtility.HtmlEncode(s);

    static string Html(List<Para> doc)
    {
        var sb = new StringBuilder("<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><style>body{font:16px/1.5 -apple-system,Segoe UI,sans-serif;max-width:46em;margin:3em auto;padding:0 1em}</style></head><body>\n");
        var inList = false;
        foreach (var p in doc)
        {
            if (p.Bullet != inList) { sb.Append(p.Bullet ? "<ul>\n" : "</ul>\n"); inList = p.Bullet; }
            if (p.PageBreak) sb.Append("<hr>\n");
            var tag = p.Bullet ? "li" : p.Level > 0 ? "h" + p.Level : "p";
            sb.Append('<').Append(tag).Append('>');
            foreach (var s in p.Spans)
            {
                var t = Esc(s.Text);
                if (s.Mono) t = "<code>" + t + "</code>";
                if (s.I) t = "<em>" + t + "</em>";
                if (s.B && p.Level == 0) t = "<strong>" + t + "</strong>";
                sb.Append(t);
            }
            sb.Append("</").Append(tag).Append(">\n");
        }
        if (inList) sb.Append("</ul>\n");
        return sb.Append("</body></html>\n").ToString();
    }

    static string RtfText(string s)
    {
        var sb = new StringBuilder();
        foreach (var c in s)
            if (c is '\\' or '{' or '}') sb.Append('\\').Append(c);
            else if (c == '\t') sb.Append("\\tab ");
            else if (c > 127) sb.Append("\\u").Append((short)c).Append('?');
            else sb.Append(c);
        return sb.ToString();
    }

    static string Rtf(List<Para> doc)
    {
        var sb = new StringBuilder(@"{\rtf1\ansi\deff0{\fonttbl{\f0 Calibri;}{\f1 Consolas;}}\fs22" + "\n");
        foreach (var p in doc)
        {
            if (p.PageBreak) sb.Append(@"\page ");
            sb.Append(@"\pard\sa120");
            if (p.Bullet) sb.Append(@"\fi-260\li360 \bullet\tab");
            var hs = p.Level switch { 1 => 40, 2 => 32, 3 => 26, _ => 0 };
            sb.Append(' ');
            foreach (var s in p.Spans)
            {
                sb.Append('{');
                if (s.B || p.Level > 0) sb.Append(@"\b");
                if (s.I) sb.Append(@"\i");
                if (s.Mono) sb.Append(@"\f1");
                if (hs > 0) sb.Append(@"\fs").Append(hs); else if (s.Size is double z) sb.Append(@"\fs").Append((int)Math.Round(z * 2));
                sb.Append(' ').Append(RtfText(s.Text)).Append('}');
            }
            sb.Append(@"\par" + "\n");
        }
        return sb.Append('}').ToString();
    }

    static void Zip(string dest, params (string name, string body)[] parts)
    {
        if (File.Exists(dest)) File.Delete(dest);
        using var z = ZipFile.Open(dest, ZipArchiveMode.Create);
        foreach (var (name, body) in parts)
        {
            var e = z.CreateEntry(name, name == "mimetype" ? CompressionLevel.NoCompression : CompressionLevel.Optimal);
            using var w = new StreamWriter(e.Open(), new UTF8Encoding(false));
            w.Write(body);
        }
    }

    static string X(string s) => System.Security.SecurityElement.Escape(s) ?? "";

    static void Docx(List<Para> doc, string dest)
    {
        var body = new StringBuilder();
        foreach (var p in doc)
        {
            body.Append("<w:p><w:pPr>");
            if (p.Level > 0) body.Append($"<w:pStyle w:val=\"Heading{p.Level}\"/>");
            else if (p.Bullet) body.Append("<w:pStyle w:val=\"ListParagraph\"/><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"1\"/></w:numPr>");
            if (p.PageBreak) body.Append("<w:pageBreakBefore/>");
            body.Append("</w:pPr>");
            foreach (var s in p.Spans)
            {
                body.Append("<w:r><w:rPr>");
                if (s.Mono) body.Append("<w:rFonts w:ascii=\"Consolas\" w:hAnsi=\"Consolas\"/>");
                if (s.B) body.Append("<w:b/>");
                if (s.I) body.Append("<w:i/>");
                if (s.Size is double z && p.Level == 0) body.Append($"<w:sz w:val=\"{(int)Math.Round(z * 2)}\"/>");
                body.Append("</w:rPr>");
                var parts = s.Text.Split('\t');
                for (var i = 0; i < parts.Length; i++) { if (i > 0) body.Append("<w:tab/>"); body.Append($"<w:t xml:space=\"preserve\">{X(parts[i])}</w:t>"); }
                body.Append("</w:r>");
            }
            body.Append("</w:p>");
        }
        const string W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        string H(int n, int size) => $"<w:style w:type=\"paragraph\" w:styleId=\"Heading{n}\"><w:name w:val=\"heading {n}\"/><w:basedOn w:val=\"Normal\"/><w:next w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=\"240\" w:after=\"80\"/><w:outlineLvl w:val=\"{n - 1}\"/></w:pPr><w:rPr><w:b/><w:sz w:val=\"{size}\"/></w:rPr></w:style>";
        Zip(dest,
            ("[Content_Types].xml", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/><Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/><Override PartName=\"/word/numbering.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml\"/></Types>"),
            ("_rels/.rels", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>"),
            ("word/_rels/document.xml.rels", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering\" Target=\"numbering.xml\"/></Relationships>"),
            ("word/styles.xml", $"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:styles xmlns:w=\"{W}\"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:cs=\"Calibri\"/><w:sz w:val=\"22\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"120\" w:line=\"264\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/></w:style>{H(1, 36)}{H(2, 30)}{H(3, 26)}<w:style w:type=\"paragraph\" w:styleId=\"ListParagraph\"><w:name w:val=\"List Paragraph\"/><w:basedOn w:val=\"Normal\"/><w:pPr><w:ind w:left=\"720\"/></w:pPr></w:style></w:styles>"),
            ("word/numbering.xml", $"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:numbering xmlns:w=\"{W}\"><w:abstractNum w:abstractNumId=\"0\"><w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"bullet\"/><w:lvlText w:val=\"•\"/><w:lvlJc w:val=\"left\"/><w:pPr><w:ind w:left=\"720\" w:hanging=\"360\"/></w:pPr></w:lvl></w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num></w:numbering>"),
            ("word/document.xml", $"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:document xmlns:w=\"{W}\"><w:body>{body}<w:sectPr><w:pgSz w:w=\"12240\" w:h=\"15840\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\" w:header=\"720\" w:footer=\"720\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"));
    }

    static void Odt(List<Para> doc, string dest)
    {
        var body = new StringBuilder();
        var inList = false;
        foreach (var p in doc)
        {
            if (p.Bullet != inList) { body.Append(p.Bullet ? "<text:list text:style-name=\"L1\">" : "</text:list>"); inList = p.Bullet; }
            var inner = new StringBuilder();
            foreach (var s in p.Spans)
            {
                var st = s.Mono ? "Mono" : s.B && s.I ? "BI" : s.B ? "B" : s.I ? "I" : null;
                var t = X(s.Text).Replace("\t", "<text:tab/>");
                inner.Append(st == null ? t : $"<text:span text:style-name=\"{st}\">{t}</text:span>");
            }
            var brk = p.PageBreak ? " text:style-name=\"Break\"" : "";
            var el = p.Level > 0 ? $"<text:h text:outline-level=\"{p.Level}\" text:style-name=\"H{p.Level}\">{inner}</text:h>" : $"<text:p{brk}>{inner}</text:p>";
            body.Append(p.Bullet ? $"<text:list-item>{el}</text:list-item>" : el);
        }
        if (inList) body.Append("</text:list>");
        const string ns = "xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" xmlns:text=\"urn:oasis:names:tc:opendocument:xmlns:text:1.0\" xmlns:style=\"urn:oasis:names:tc:opendocument:xmlns:style:1.0\" xmlns:fo=\"urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0\"";
        string Ts(string name, string props) => $"<style:style style:name=\"{name}\" style:family=\"text\"><style:text-properties {props}/></style:style>";
        string Hs(int n, string size) => $"<style:style style:name=\"H{n}\" style:family=\"paragraph\"><style:paragraph-properties fo:margin-top=\"0.15in\" fo:margin-bottom=\"0.05in\"/><style:text-properties fo:font-size=\"{size}\" fo:font-weight=\"bold\"/></style:style>";
        var styles = Ts("B", "fo:font-weight=\"bold\"") + Ts("I", "fo:font-style=\"italic\"") + Ts("BI", "fo:font-weight=\"bold\" fo:font-style=\"italic\"") + Ts("Mono", "style:font-name=\"Consolas\" fo:font-family=\"Consolas\"")
            + Hs(1, "18pt") + Hs(2, "15pt") + Hs(3, "13pt")
            + "<style:style style:name=\"Break\" style:family=\"paragraph\"><style:paragraph-properties fo:break-before=\"page\"/></style:style>"
            + "<text:list-style style:name=\"L1\"><text:list-level-style-bullet text:level=\"1\" text:bullet-char=\"•\"><style:list-level-properties text:space-before=\"0.25in\" text:min-label-width=\"0.2in\"/></text:list-level-style-bullet></text:list-style>";
        Zip(dest,
            ("mimetype", "application/vnd.oasis.opendocument.text"),
            ("META-INF/manifest.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><manifest:manifest xmlns:manifest=\"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\" manifest:version=\"1.2\"><manifest:file-entry manifest:full-path=\"/\" manifest:media-type=\"application/vnd.oasis.opendocument.text\"/><manifest:file-entry manifest:full-path=\"content.xml\" manifest:media-type=\"text/xml\"/></manifest:manifest>"),
            ("content.xml", $"<?xml version=\"1.0\" encoding=\"UTF-8\"?><office:document-content {ns} office:version=\"1.2\"><office:automatic-styles>{styles}</office:automatic-styles><office:body><office:text>{body}</office:text></office:body></office:document-content>"));
    }

    /// Letter pages, one-inch margins, word wrap, headings and bullets. Calibri when it's there.
    static void Pdf(List<Para> doc, string dest)
    {
        WinFonts.Install();
        using var pdf = new PdfSharp.Pdf.PdfDocument();
        const double W = 612, Hh = 792, M = 72;
        PdfSharp.Pdf.PdfPage? page = null; XGraphics? g = null; double y = 0;
        void NewPage() { g?.Dispose(); page = pdf.AddPage(); page.Width = XUnit.FromPoint(W); page.Height = XUnit.FromPoint(Hh); g = XGraphics.FromPdfPage(page); y = M; }
        NewPage();
        var fonts = new Dictionary<string, XFont>();
        XFont F(Span s, double size, bool bold)
        {
            var fam = s.Mono ? "Consolas" : "Calibri";
            var style = (bold ? XFontStyleEx.Bold : XFontStyleEx.Regular) | (s.I ? XFontStyleEx.Italic : XFontStyleEx.Regular);
            var key = $"{fam}{size}{style}";
            if (!fonts.TryGetValue(key, out var f)) fonts[key] = f = new XFont(fam, size, style);
            return f;
        }
        foreach (var p in doc)
        {
            if (p.PageBreak && y > M) NewPage();
            var baseSize = p.Level switch { 1 => 20, 2 => 16, 3 => 13, _ => 11 };
            var indent = p.Bullet ? 18.0 : 0;
            var before = p.Level > 0 ? baseSize * 0.7 : 0;
            if (y > M) y += before;
            // words with their own font, wrapped into lines
            var words = new List<(string text, XFont font)>();
            foreach (var s in p.Spans)
            {
                var font = F(s, p.Level > 0 ? baseSize : s.Size ?? baseSize, s.B || p.Level > 0);
                foreach (var m in Regex.Matches(s.Text.Replace("\t", "    "), @"\S+\s*").Cast<Match>()) words.Add((m.Value, font));
            }
            if (words.Count == 0) { y += baseSize * 0.9; continue; }
            var lines = new List<List<(string, XFont)>>(); var cur = new List<(string, XFont)>(); double wcur = 0;
            var maxW = W - M * 2 - indent;
            foreach (var (t, f) in words)
            {
                var ww = g!.MeasureString(t, f).Width;
                if (wcur + g.MeasureString(t.TrimEnd(), f).Width > maxW && cur.Count > 0) { lines.Add(cur); cur = new(); wcur = 0; }
                cur.Add((t, f)); wcur += ww;
            }
            if (cur.Count > 0) lines.Add(cur);
            var first = true;
            foreach (var line in lines)
            {
                var lh = line.Max(x => x.Item2.Size) * 1.3;
                if (y + lh > Hh - M) NewPage();
                var x = M + indent;
                if (first && p.Bullet) g!.DrawString("•", F(new Span(), baseSize, false), XBrushes.Black, M + 4, y + lh * 0.78);
                foreach (var (t, f) in line) { g!.DrawString(t, f, XBrushes.Black, x, y + lh * 0.78); x += g.MeasureString(t, f).Width; }
                y += lh; first = false;
            }
            y += p.Level > 0 ? 4 : 6;
        }
        g?.Dispose();
        pdf.Save(dest);
    }

    // MARK: images and PDF pages

    static BitmapSource LoadImage(string src)
    {
        using var fs = File.OpenRead(src);
        var f = BitmapDecoder.Create(fs, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad).Frames[0];
        f.Freeze();
        return f;
    }

    static void ImageToPdf(string src, string dest)
    {
        using var pdf = new PdfSharp.Pdf.PdfDocument();
        // through PNG, so anything Windows can open (HEIC, WebP, TIFF…) works
        var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(LoadImage(src)));
        var ms = new MemoryStream(); enc.Save(ms); ms.Position = 0;
        using var img = XImage.FromStream(ms);
        var page = pdf.AddPage();
        page.Width = XUnit.FromPoint(img.PointWidth); page.Height = XUnit.FromPoint(img.PointHeight);
        using (var g = XGraphics.FromPdfPage(page)) g.DrawImage(img, 0, 0, img.PointWidth, img.PointHeight);
        pdf.Save(dest);
    }

    static BitmapSource RenderPdfPage(string file, int index, double scale)
    {
        return Run(async () =>
        {
            var sf = await Windows.Storage.StorageFile.GetFileFromPathAsync(file);
            var doc = await WinPdf.PdfDocument.LoadFromFileAsync(sf);
            using var p = doc.GetPage((uint)index);
            using var ms = new Windows.Storage.Streams.InMemoryRandomAccessStream();
            await p.RenderToStreamAsync(ms, new WinPdf.PdfPageRenderOptions { DestinationWidth = (uint)(p.Size.Width * scale), BackgroundColor = Windows.UI.Color.FromArgb(255, 255, 255, 255) });
            ms.Seek(0);
            var bmp = new BitmapImage();
            bmp.BeginInit(); bmp.CacheOption = BitmapCacheOption.OnLoad; bmp.StreamSource = ms.AsStreamForRead(); bmp.EndInit(); bmp.Freeze();
            return (BitmapSource)bmp;
        });
    }

    static List<string> PdfToImages(string src, string ext, string outDir, double q)
    {
        var count = Run(async () => (int)(await WinPdf.PdfDocument.LoadFromFileAsync(await Windows.Storage.StorageFile.GetFileFromPathAsync(src))).PageCount);
        var out_ = new List<string>();
        for (var i = 0; i < count; i++)
        {
            BitmapSource img = RenderPdfPage(src, i, 2);
            BitmapEncoder enc = ext switch { "png" => new PngBitmapEncoder(), "tiff" => new TiffBitmapEncoder(), _ => new JpegBitmapEncoder { QualityLevel = (int)Math.Clamp(q * 100, 10, 100) } };
            if (enc is JpegBitmapEncoder) img = new FormatConvertedBitmap(img, PixelFormats.Bgr24, null, 0);
            enc.Frames.Add(BitmapFrame.Create(img));
            var dest = RemoteApi.UniquePath(Path.Combine(outDir, Path.GetFileNameWithoutExtension(src) + (count > 1 ? $" – page {i + 1}" : "") + "." + ext));
            using (var f = File.Create(dest)) enc.Save(f);
            out_.Add(dest);
        }
        return out_;
    }

    public static string Ocr(BitmapSource img) => Run(async () =>
    {
        var enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(img));
        using var ms = new MemoryStream(); enc.Save(ms);
        using var ras = new Windows.Storage.Streams.InMemoryRandomAccessStream();
        await ras.WriteAsync(ms.ToArray().AsBuffer());
        ras.Seek(0);
        var dec = await Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(ras);
        using var sb = await dec.GetSoftwareBitmapAsync(Windows.Graphics.Imaging.BitmapPixelFormat.Bgra8, Windows.Graphics.Imaging.BitmapAlphaMode.Premultiplied);
        var engine = Windows.Media.Ocr.OcrEngine.TryCreateFromUserProfileLanguages() ?? throw new RemoteError("Windows has no text-recognition language installed");
        var r = await engine.RecognizeAsync(sb);
        return string.Join("\n", r.Lines.Select(l => l.Text));
    });

    // MARK: Word and LibreOffice, when they're installed

    static bool Word(string src, string ext, string dest)
    {
        if (!Store.Bool("convert.useWord", true)) return false;
        var t = Type.GetTypeFromProgID("Word.Application");
        if (t == null) return false;
        var fmt = ext switch { "doc" => 0, "txt" => 7, "rtf" => 6, "html" => 10, "docx" => 16, "pdf" => 17, "odt" => 23, _ => -1 };
        if (fmt < 0) return false;
        return Sta(() =>
        {
            dynamic? word = null;
            try
            {
                word = Activator.CreateInstance(t)!;
                word.Visible = false; word.DisplayAlerts = 0;
                dynamic d = word.Documents.Open(src, false, true, false);
                if (fmt == 7) d.SaveAs2(dest, fmt, Encoding: 65001); else d.SaveAs2(dest, fmt);
                d.Close(false);
                return File.Exists(dest);
            }
            catch { return false; }
            finally { try { word?.Quit(false); } catch { } }
        });
    }

    static string? soffice;
    static bool Office(string src, string ext, string dest)
    {
        soffice ??= new[] { Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86) }
            .Select(p => Path.Combine(p, "LibreOffice", "program", "soffice.exe")).FirstOrDefault(File.Exists) ?? "";
        if (soffice.Length == 0) return false;
        var tmp = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), "triage-convert-" + Guid.NewGuid().ToString("N")[..8])).FullName;
        var filter = ext == "doc" ? "doc:\"MS Word 97\"" : ext == "txt" ? "txt:Text" : ext;
        Platform.Run(soffice, $"--headless --convert-to {filter} --outdir \"{tmp}\" \"{src}\"", 120_000);
        var made = Directory.EnumerateFiles(tmp).FirstOrDefault();
        if (made == null) return false;
        File.Move(made, dest, true);
        try { Directory.Delete(tmp, true); } catch { }
        return true;
    }

    // MARK: threads

    static T Sta<T>(Func<T> f)
    {
        T result = default!; Exception? err = null;
        var th = new Thread(() => { try { result = f(); } catch (Exception e) { err = e; } });
        th.SetApartmentState(ApartmentState.STA);
        th.Start(); th.Join();
        if (err != null) throw err;
        return result;
    }

    static T Run<T>(Func<System.Threading.Tasks.Task<T>> f) => System.Threading.Tasks.Task.Run(f).GetAwaiter().GetResult();
}
