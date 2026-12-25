import SwiftUI
import PDFKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - PDF Editor on the phone
//
// Opens a PDF from the Mac (or the iPhone), and edits it here with the finger or Pencil:
// draw and mark up, highlight / underline / strike text, type text boxes, sign, drop in pictures, redact for real
// (redacted pages are flattened so the hidden words are gone), fill forms, and organize pages. Saves back to the Mac
// (replacing the original, which goes to the Trash, or as a copy) or shares from the phone.

struct PDFEditorScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var pickingMac = false
    @State private var pickingPhone = false
    @State private var open: PDFSource?
    @State private var loading: String?
    @State private var error: String?
    @State private var toast: String?
    @AppStorage("pdf.recent") private var recentRaw = ""

    private var recent: [String] { recentRaw.split(separator: "\n").map(String.init).filter { !$0.isEmpty } }

    var body: some View {
        Page("PDF Editor", help: "Open a PDF from the \(W.mac) or the iPhone. The pencil draws, T adds text, the signature signs, the picture adds a photo, the box blacks out, the eraser removes marks, and the grid rearranges pages. Select text to highlight or redact it.") {
            Section {
                Button { pickingMac = true } label: { GoRow(icon: "computer", title: "Open a PDF on \(link.macName)") }.buttonStyle(.rowPress)
                Button { pickingPhone = true } label: { GoRow(icon: "phone", title: "Open a PDF on this \(UIDevice.current.model)") }.buttonStyle(.rowPress)
            } footer: {
                Text("Draw, highlight, add text, sign, insert pictures, redact, fill forms, and rearrange pages. Save back to the \(W.mac) or share it.")
            }
            if !recent.isEmpty {
                Section(header: Text("Recent on \(link.macName)")) {
                    ForEach(recent, id: \.self) { p in
                        Button { Task { await openMac(p) } } label: { GoRow(icon: "pdf", title: (p as NSString).lastPathComponent) }.buttonStyle(.rowPress)
                    }
                }
            }
        }
        .overlay {
            if let loading {
                VStack(spacing: 10) { ProgressView(); Text(loading).type(.footnote.weight(.semibold)) }
                    .padding(20).frame(width: 260).modifier(Carded()).shadow(color: Skins.tokens.shadow, radius: 20, y: 8)
            }
        }
        .skinSheet(isPresented: $pickingMac) {
            MacFilePicker(title: "Open a PDF", exts: ["pdf"], multiple: false) { picked in
                if let p = picked.first { Task { await openMac(p.path) } }
            }
        }
        .fileImporter(isPresented: $pickingPhone, allowedContentTypes: [.pdf]) { r in
            guard case .success(let u) = r else { return }
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(u.lastPathComponent)
            try? FileManager.default.removeItem(at: tmp)
            do { try FileManager.default.copyItem(at: u, to: tmp); open = PDFSource(local: tmp, macPath: nil) }
            catch { self.error = error.localizedDescription }
        }
        .navigationDestination(item: $open) { src in PDFEditView(source: src) }
        .toolChrome(error: $error, toast: $toast)
    }

    private func openMac(_ path: String) async {
        loading = "Getting \((path as NSString).lastPathComponent)…"
        do {
            let u = try await link.download(path) { _ in }
            open = PDFSource(local: u, macPath: path)
            recentRaw = ([path] + recent.filter { $0 != path }).prefix(6).joined(separator: "\n")
        } catch { self.error = error.localizedDescription }
        loading = nil
    }
}

struct PDFSource: Hashable, Identifiable {
    let local: URL
    let macPath: String?
    var id: URL { local }
}

// MARK: - The editor

enum PDFMode: Equatable { case view, draw, place, erase, box }

final class ImageStamp: PDFAnnotation {
    var image: UIImage = UIImage()
    convenience init(image: UIImage, bounds: CGRect) {
        self.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.image = image
    }
    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        guard let cg = image.cgImage else { return }
        context.saveGState()
        context.interpolationQuality = .high
        context.draw(cg, in: bounds)
        context.restoreGState()
    }
}

@MainActor
final class PDFEditorModel: NSObject, ObservableObject, PDFPageOverlayViewProvider {
    let view = PDFView()
    @Published var mode: PDFMode = .view
    @Published var ink: InkKind = .pen { didSet { applyInk() } }
    @Published var inkColor: UIColor = .systemBlue { didSet { applyInk() } }
    @Published var inkWidth: CGFloat = 3 { didSet { applyInk() } }
    @Published var dirty = false
    @Published var hasSelection = false
    @Published var pageLabel = ""
    @Published var canUndo = false
    var placing: Placeable?
    private var canvases: [PDFPage: PKCanvasView] = [:]
    private var added: [(PDFAnnotation, PDFPage)] = []
    private var redacted: Set<PDFPage> = []
    private var boxStart: CGPoint?
    private var boxAnn: PDFAnnotation?

    enum Placeable { case text(String, UIColor), image(UIImage, CGFloat) }
    enum InkKind: String, CaseIterable { case pen, marker, eraser }

    private var inkTool: PKTool {
        switch ink {
        case .pen: return PKInkingTool(.pen, color: inkColor, width: inkWidth)
        case .marker: return PKInkingTool(.marker, color: inkColor, width: inkWidth * 5)
        case .eraser: return PKEraserTool(.vector)
        }
    }
    private func applyInk() { for c in canvases.values { c.tool = inkTool } }

    /// PDFView's own scroll view (to keep the place while annotations change, and to scroll with two fingers while drawing).
    private lazy var scroller: UIScrollView? = {
        func find(_ v: UIView) -> UIScrollView? {
            if let s = v as? UIScrollView { return s }
            for sub in v.subviews { if let s = find(sub) { return s } }
            return nil
        }
        return find(view)
    }()

    /// Do something to the document without the view jumping somewhere else.
    func keepPlace(_ body: () -> Void) {
        let sv = scroller, off = sv?.contentOffset, scale = view.scaleFactor
        body()
        let restore: @MainActor () -> Void = { [weak self] in
            guard let self, let sv, let off else { return }
            if abs(self.view.scaleFactor - scale) > 0.0001 { self.view.scaleFactor = scale }
            if sv.contentOffset != off { sv.setContentOffset(off, animated: false) }
        }
        restore()
        DispatchQueue.main.async { restore() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { restore() }
    }

    init(doc: PDFDocument) {
        super.init()
        view.pageOverlayViewProvider = self
        view.document = doc
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.pageShadowsEnabled = true
        view.isFindInteractionEnabled = true
        NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged), name: .PDFViewSelectionChanged, object: view)
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: view)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.delegate = self
        view.addGestureRecognizer(tap)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.delegate = self
        view.addGestureRecognizer(pan)
        pageChanged()
    }

    var doc: PDFDocument { view.document ?? PDFDocument() }

    @objc private func selectionChanged() {
        let has = !(view.currentSelection?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if has != hasSelection { hasSelection = has }
    }
    @objc private func pageChanged() {
        guard let p = view.currentPage else { return }
        let l = "\(doc.index(for: p) + 1) of \(doc.pageCount)"
        if l != pageLabel { pageLabel = l }
    }

    // MARK: Drawing (PencilKit on top of each page)

    func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        let c = canvases[page] ?? {
            let c = PKCanvasView()
            c.backgroundColor = .clear
            c.isOpaque = false
            c.drawingPolicy = .anyInput
            c.tool = inkTool
            canvases[page] = c
            return c
        }()
        c.isUserInteractionEnabled = mode == .draw
        return c
    }

    func setMode(_ m: PDFMode) {
        if mode == .draw && m != .draw { commitDrawings() }
        mode = m
        view.isInMarkupMode = m == .draw
        for c in canvases.values { c.isUserInteractionEnabled = m == .draw; c.tool = inkTool }
        // One finger draws, two fingers scroll and zoom.
        scroller?.panGestureRecognizer.minimumNumberOfTouches = m == .draw ? 2 : 1
        if m != .view { view.clearSelection() }
    }

    /// Strokes become real ink annotations (they open in Preview and Acrobat as markup).
    private func commitDrawings() { keepPlace { commitDrawingsNow() } }
    private func commitDrawingsNow() {
        let s = max(view.scaleFactor, 0.01)
        for (page, c) in canvases where !c.drawing.strokes.isEmpty {
            for stroke in c.drawing.strokes {
                let pts = Array(stroke.path.interpolatedPoints(by: .distance(1.5)))
                guard let first = pts.first else { continue }
                let toPage: (CGPoint) -> CGPoint = { p in self.view.convert(c.convert(p.applying(stroke.transform), to: self.view), to: page) }
                let path = UIBezierPath()
                path.move(to: toPage(first.location))
                for p in pts.dropFirst() { path.addLine(to: toPage(p.location)) }
                if pts.count == 1 { path.addLine(to: toPage(first.location).applying(.init(translationX: 0.5, y: 0.5))) }
                let width = max((pts.map(\.size.width).reduce(0, +) / CGFloat(pts.count)) / s, 0.5)
                let bounds = path.bounds.insetBy(dx: -width * 2, dy: -width * 2)
                path.apply(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY))
                let a = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
                let border = PDFBorder(); border.lineWidth = width
                a.border = border
                var color = stroke.ink.color.resolvedColor(with: .current)
                if stroke.ink.inkType == .marker { color = color.withAlphaComponent(0.35) }
                a.color = color
                a.add(path)
                add(a, to: page)
            }
            c.drawing = PKDrawing()
        }
    }

    // MARK: Text markup from a selection

    func markSelection(_ type: PDFAnnotationSubtype) {
        guard let sel = view.currentSelection else { return }
        keepPlace {
        for line in sel.selectionsByLine() {
            for page in line.pages {
                let b = line.bounds(for: page)
                let a = PDFAnnotation(bounds: b, forType: type, withProperties: nil)
                a.color = type == .highlight ? UIColor.systemYellow.withAlphaComponent(0.5) : (type == .strikeOut ? .systemRed : .systemBlue)
                add(a, to: page)
            }
        }
        view.clearSelection()
        }
    }

    func redactSelection() {
        guard let sel = view.currentSelection else { return }
        keepPlace {
            for line in sel.selectionsByLine() {
                for page in line.pages { blackBox(line.bounds(for: page).insetBy(dx: -1, dy: -1), on: page) }
            }
            view.clearSelection()
        }
    }

    var selectedText: String { view.currentSelection?.string ?? "" }

    /// "Edit" words: white out the selected words and type the new ones in the same font, size, color and position,
    /// read from the PDF itself. Numbers keep their right edge (columns of amounts stay lined up).
    func replaceSelection(with text: String) {
        guard let sel = view.currentSelection else { return }
        let lines = sel.selectionsByLine()
        guard let first = lines.first, let page = first.pages.first else { return }
        let old = (sel.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let look = Self.look(of: sel, fallbackSize: first.bounds(for: page).height * 0.8)
        keepPlace {
            var box = CGRect.null
            for line in lines {
                for p in line.pages where p == page {
                    let b = line.bounds(for: p)
                    box = box.union(b)
                    let cover = PDFAnnotation(bounds: b.insetBy(dx: -0.5, dy: -0.5), forType: .square, withProperties: nil)
                    cover.color = .white; cover.interiorColor = .white
                    let nb = PDFBorder(); nb.lineWidth = 0; cover.border = nb
                    add(cover, to: page)
                }
            }
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !box.isNull else { view.clearSelection(); return }
            let attrs: [NSAttributedString.Key: Any] = [.font: look.font]
            let need = (t as NSString).size(withAttributes: attrs)
            let numeric = old.range(of: #"^[\$€£(\-+]?\s*[\d.,]+\)?%?$"#, options: .regularExpression) != nil
            // freeText draws its text a couple of points in from the box edge; pad by that so the words land where the old ones were
            let pad: CGFloat = 2
            let lineH = max(box.height, look.font.lineHeight)
            let width = need.width + pad * 2 + 2
            let x = numeric ? box.maxX + pad - width : box.minX - pad
            let r = CGRect(x: x, y: box.maxY - lineH - pad, width: width, height: lineH + pad * 2)
            let a = PDFAnnotation(bounds: r, forType: .freeText, withProperties: nil)
            a.contents = t; a.font = look.font; a.fontColor = look.color; a.color = .clear
            a.alignment = numeric ? .right : .left
            let b = PDFBorder(); b.lineWidth = 0; a.border = b
            add(a, to: page)
            view.clearSelection()
        }
    }

    /// The font, size and color of the first real character in a selection, as the PDF draws it.
    static func look(of sel: PDFSelection, fallbackSize: CGFloat) -> (font: UIFont, color: UIColor) {
        var font = UIFont.systemFont(ofSize: max(min(fallbackSize, 36), 6))
        var color = UIColor.black
        guard let a = sel.attributedString, a.length > 0 else { return (font, color) }
        let str = a.string as NSString
        var i = 0
        while i < str.length - 1, let u = UnicodeScalar(str.character(at: i)), CharacterSet.whitespacesAndNewlines.contains(u) { i += 1 }
        if let f = a.attribute(.font, at: i, effectiveRange: nil) as? UIFont { font = usable(f) }
        if let c = a.attribute(.foregroundColor, at: i, effectiveRange: nil) as? UIColor { color = c }
        return (font, color)
    }

    /// PDFs embed font subsets ("ABCDEF+Helvetica-Bold"); find the same face on the phone, or the closest one.
    static func usable(_ f: UIFont) -> UIFont {
        let size = f.pointSize
        var name = f.fontName
        if let plus = name.firstIndex(of: "+"), name.distance(from: name.startIndex, to: plus) == 6 { name = String(name[name.index(after: plus)...]) }
        if let exact = UIFont(name: name, size: size) { return exact }
        let lower = name.lowercased()
        let bold = lower.contains("bold") || lower.contains("black") || lower.contains("heavy") || lower.contains("semibold")
        let italic = lower.contains("italic") || lower.contains("oblique")
        let family: String? =
            lower.contains("helvetica") || lower.contains("arial") ? "Helvetica" :
            lower.contains("times") || lower.contains("serif") && !lower.contains("sans") ? "Times New Roman" :
            lower.contains("courier") || lower.contains("mono") ? "Courier New" :
            lower.contains("georgia") ? "Georgia" : lower.contains("verdana") ? "Verdana" : nil
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        if let family {
            let d = UIFontDescriptor(fontAttributes: [.family: family])
            return UIFont(descriptor: d.withSymbolicTraits(traits) ?? d, size: size)
        }
        let sys = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        return italic ? UIFont(descriptor: sys.fontDescriptor.withSymbolicTraits(traits) ?? sys.fontDescriptor, size: size) : sys
    }

    private func blackBox(_ r: CGRect, on page: PDFPage) {
        let a = PDFAnnotation(bounds: r, forType: .square, withProperties: nil)
        a.color = .black
        a.interiorColor = .black
        a.setValue("triage-redact", forAnnotationKey: .name)
        add(a, to: page)
        redacted.insert(page)
    }

    // MARK: Taps and drags on the page

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let loc = g.location(in: view)
        guard let page = view.page(for: loc, nearest: true) else { return }
        let pt = view.convert(loc, to: page)
        switch mode {
        case .place:
            guard let what = placing else { return }
            keepPlace {
            switch what {
            case .text(let s, let color):
                let font = UIFont.systemFont(ofSize: 14)
                let size = (s as NSString).boundingRect(with: CGSize(width: 320, height: 2000), options: .usesLineFragmentOrigin,
                                                        attributes: [.font: font], context: nil).size
                let a = PDFAnnotation(bounds: CGRect(x: pt.x, y: pt.y - size.height - 6, width: size.width + 10, height: size.height + 8),
                                      forType: .freeText, withProperties: nil)
                a.contents = s
                a.font = font
                a.fontColor = color
                a.color = .clear
                let b = PDFBorder(); b.lineWidth = 0; a.border = b
                add(a, to: page)
            case .image(let img, let width):
                let h = width * img.size.height / max(img.size.width, 1)
                add(ImageStamp(image: img, bounds: CGRect(x: pt.x - width / 2, y: pt.y - h / 2, width: width, height: h)), to: page)
            }
            }
            placing = nil
            setMode(.view)
        case .erase:
            if let a = page.annotation(at: pt), a.type != "Widget" { keepPlace {
                if (a.value(forAnnotationKey: .name) as? String) == "triage-redact" { redacted.remove(page) }
                page.removeAnnotation(a)
                added.removeAll { $0.0 === a }
                canUndo = !added.isEmpty
                dirty = true
            } }
        default: break
        }
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        guard mode == .box else { return }
        let loc = g.location(in: view)
        guard let page = view.page(for: loc, nearest: true) else { return }
        let pt = view.convert(loc, to: page)
        switch g.state {
        case .began:
            boxStart = pt
        case .changed:
            guard let s = boxStart else { return }
            let r = CGRect(x: min(s.x, pt.x), y: min(s.y, pt.y), width: abs(pt.x - s.x), height: abs(pt.y - s.y))
            if let b = boxAnn { b.bounds = r } else {
                let b = PDFAnnotation(bounds: r, forType: .square, withProperties: nil)
                b.color = .systemRed; b.interiorColor = UIColor.black.withAlphaComponent(0.6)
                page.addAnnotation(b); boxAnn = b
            }
        case .ended, .cancelled:
            if let b = boxAnn {
                b.page?.removeAnnotation(b)
                if b.bounds.width > 4 && b.bounds.height > 4 { blackBox(b.bounds, on: page) }
            }
            boxAnn = nil; boxStart = nil
        default: break
        }
    }

    private func add(_ a: PDFAnnotation, to page: PDFPage) {
        page.addAnnotation(a)
        added.append((a, page))
        if !canUndo { canUndo = true }
        if !dirty { dirty = true }
    }

    func undo() {
        guard let (a, page) = added.popLast() else { return }
        keepPlace { page.removeAnnotation(a) }
        if (a.value(forAnnotationKey: .name) as? String) == "triage-redact",
           !page.annotations.contains(where: { ($0.value(forAnnotationKey: .name) as? String) == "triage-redact" }) { redacted.remove(page) }
        canUndo = !added.isEmpty
    }

    func place(_ p: Placeable) { placing = p; setMode(.place) }

    // MARK: Pages

    func pagesChanged() { dirty = true; view.layoutDocumentView(); pageChanged() }

    // MARK: Saving

    /// Redacted pages become pictures (the words under the black boxes are gone for good); pictures and signatures
    /// are flattened into the page; everything else stays as real, editable annotations.
    func exportData() throws -> Data {
        if mode == .draw { setMode(.view) }
        let d = doc
        for page in redacted {
            let i = d.index(for: page)
            guard i != NSNotFound else { continue }
            let box = page.bounds(for: .mediaBox)
            let img = page.thumbnail(of: CGSize(width: box.width * 2.5, height: box.height * 2.5), for: .mediaBox)
            guard let flat = PDFPage(image: img) else { continue }
            d.removePage(at: i)
            d.insert(flat, at: i)
        }
        redacted = []
        let stamps = (0..<d.pageCount).contains { d.page(at: $0)?.annotations.contains { $0 is ImageStamp } ?? false }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        let ok = stamps ? d.write(to: url, withOptions: [.burnInAnnotationsOption: true]) : d.write(to: url)
        guard ok, let data = try? Data(contentsOf: url) else { throw LinkError("Couldn't write the PDF") }
        try? FileManager.default.removeItem(at: url)
        return data
    }
}

extension PDFEditorModel: UIGestureRecognizerDelegate {
    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        !(g is UIPanGestureRecognizer)
    }
    nonisolated func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        MainActor.assumeIsolated {
            if g is UIPanGestureRecognizer { return mode == .box }
            return mode == .place || mode == .erase
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let model: PDFEditorModel
    func makeUIView(context: Context) -> PDFView { model.view }
    func updateUIView(_ v: PDFView, context: Context) {}
}

struct PDFEditView: View {
    let source: PDFSource
    @EnvironmentObject var link: MacLink
    @Environment(\.dismiss) private var dismiss
    @StateObject private var m: PDFEditorModel
    @State private var askText = false
    @State private var text = ""
    @State private var textColor = Color.black
    @State private var signing = false
    @State private var photo: PhotosPickerItem?
    @State private var showPages = false
    @State private var saving: String?
    @State private var askSave = false
    @State private var share: URL?
    @State private var error: String?
    @State private var toast: String?
    @State private var confirmLeave = false
    @State private var editingWords = false

    init(source: PDFSource) {
        self.source = source
        _m = StateObject(wrappedValue: PDFEditorModel(doc: PDFDocument(url: source.local) ?? PDFDocument()))
    }

    private var hint: String? {
        switch m.mode {
        case .place: return "Tap the page where it goes"
        case .erase: return "Tap a mark, box, picture, or note to remove it"
        case .box: return "Drag over what to black out"
        case .draw: return nil
        case .view: return nil
        }
    }

    var body: some View {
        PDFKitView(model: m)
            .overlay(alignment: .top) {
                if let hint {
                    Worn { $0.strip(Strip(text: hint)) }.padding(.top, 8).padding(.horizontal, 16)
                }
            }
            .overlay(alignment: .bottom) {
                if m.mode == .draw { inkBar }
                else if m.hasSelection && m.mode == .view { selectionBar }
            }
            .overlay {
                if let saving {
                    VStack(spacing: 10) { ProgressView(); Text(saving).type(.footnote.weight(.semibold)) }
                        .padding(20).frame(width: 260).modifier(Carded()).shadow(color: Skins.tokens.shadow, radius: 20, y: 8)
                }
            }
            .modifier(PageFrame(title: source.local.lastPathComponent, items: AnyView(top), foot: AnyView(bottom),
                                leave: BarButton(title: "Close") { if m.dirty { confirmLeave = true } else { dismiss() } }))
            .ask("Add text", isPresented: $askText) {
                TextField("Text", text: $text).askField()
                Button("Black") { place(.black) }
                Button("Blue") { place(.systemBlue) }
                Button("Red") { place(.systemRed) }
            } message: { Text("Pick a color, then tap where it goes.") }
            .ask("Change these words", isPresented: $editingWords) {
                TextField("New words", text: $text).askField()
                Button("Replace") { m.replaceSelection(with: text) }
            } message: { Text("Covers the selected words and types yours in their place. Leave empty to just white them out.") }
            .skinSheet(isPresented: $signing) { SignatureSheet { img in m.place(.image(img, 150)) } }
            .skinSheet(isPresented: $showPages) { PagesSheet(model: m) }
            .skinSheet(item: Binding(get: { share.map { ShareItem(url: $0) } }, set: { share = $0?.url })) { s in ShareSheet(items: [s.url]) }
            .ask("Save to \(link.macName)", isPresented: $askSave) {
                Button("Replace the original") { Task { await saveMac(replace: true) } }
                Button("Save as a copy") { Task { await saveMac(replace: false) } }
            } message: { Text("Replacing moves the original to the \(W.trash) on the \(W.mac), so you can get it back.") }
            .ask("Leave without saving?", isPresented: $confirmLeave) {
                Button("Discard changes", role: .destructive) { dismiss() }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) { m.place(.image(img, 220)) }
                    photo = nil
                }
            }
            .toolChrome(error: $error, toast: $toast)
    }

    @ViewBuilder private var top: some View {
        BarIcon("undo", "Undo") { m.undo() }.disabled(!m.canUndo).opacity(m.canUndo ? 1 : 0.4)
            Menu {
                if source.macPath != nil && link.canEdit { Button { askSave = true } label: { Label("Save to \(link.macName)", systemImage: "laptopcomputer") } }
                else if link.canEdit { Button { Task { await saveMacNew() } } label: { Label("Save to \(link.macName) (Downloads)", systemImage: "laptopcomputer") } }
                Button { exportShare() } label: { Label("Share or save to iPhone", systemImage: "square.and.arrow.up") }
                if let p = source.macPath, link.canEdit {
                    Button { Task { _ = try? await link.call("open", ["path": p]); flash($toast, "Opened on \(link.macName)") } } label: {
                        Label("Edit existing words on the \(W.mac)", systemImage: "character.cursor.ibeam")
                    }
                }
            } label: { Text("Save").type(.body.weight(.semibold)).foregroundStyle(Color.phosphor).frame(minHeight: 44).padding(.trailing, 12).contentShape(Rectangle()) }
    }

    private var bottom: some View {
        HStack(spacing: 0) {
            tool("pencil.tip.crop.circle", "Draw", .draw) { m.setMode(m.mode == .draw ? .view : .draw) }
            BarIcon("textformat", "Add text") { text = ""; askText = true }.frame(maxWidth: .infinity)
            BarIcon("pdf", "Sign") { signing = true }.frame(maxWidth: .infinity)
            PhotosPicker(selection: $photo, matching: .images) { Icon("picture", label: "Add a picture").type(.title3.weight(.regular)).foregroundStyle(Color.ink).frame(width: 44, height: 44) }.frame(maxWidth: .infinity)
            tool("rectangle.fill", "Black out", .box) { m.setMode(m.mode == .box ? .view : .box) }
            tool("eraser", "Erase", .erase) { m.setMode(m.mode == .erase ? .view : .erase) }
            BarIcon("grid", "Pages") { m.setMode(.view); showPages = true }.frame(maxWidth: .infinity)
            BarIcon("search", "Find") { m.view.findInteraction.presentFindNavigator(showingReplace: false) }.frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink)
    }

    private func tool(_ symbol: String, _ label: String, _ mode: PDFMode, _ action: @escaping () -> Void) -> some View {
        let on = m.mode == mode
        return BarIcon(symbol, label, action).foregroundStyle(on ? Color.phosphor : Color.ink)
            .background(on ? Skins.tokens.selection : .clear, in: RoundedRectangle(cornerRadius: min(22, Skins.tokens.radius)))
            .accessibilityAddTraits(on ? .isSelected : []).frame(maxWidth: .infinity)
    }

    private var inkBar: some View {
        HStack(spacing: 14) {
            ForEach(PDFEditorModel.InkKind.allCases, id: \.self) { k in
                Button { m.ink = k } label: {
                    Icon(k == .pen ? "pencil.tip" : k == .marker ? "highlighter" : "eraser", label: k == .pen ? "Pen" : k == .marker ? "Highlighter" : "Eraser")
                        .frame(width: 34, height: 34)
                        .background(m.ink == k ? Skins.tokens.selection : .clear, in: RoundedRectangle(cornerRadius: min(17, Skins.tokens.radius)))
                }
            }
            Divider().frame(height: 24)
            ForEach([UIColor.black, .systemBlue, .systemRed, .systemYellow, .systemGreen], id: \.self) { c in
                Button { m.inkColor = c; if m.ink == .eraser { m.ink = .pen } } label: {
                    Circle().fill(Color(c)).frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.ink, lineWidth: m.inkColor == c && m.ink != .eraser ? 2.5 : 0).padding(-4))
                }
            }
            Divider().frame(height: 24)
            Button { m.inkWidth = m.inkWidth >= 8 ? 2 : m.inkWidth * 2 } label: {
                Circle().frame(width: 4 + m.inkWidth * 1.6, height: 4 + m.inkWidth * 1.6).frame(width: 26, height: 26)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .modifier(Floating())
        .padding(.bottom, 12)
        .overlay(alignment: .top) {
            Text("One finger draws · two fingers scroll").type(.caption2).foregroundStyle(Color.quiet).offset(y: -18)
        }
    }

    private var selectionBar: some View {
        HStack(spacing: 18) {
            Button { text = m.selectedText; editingWords = true } label: { Label("Change words", symbol: "character.cursor.ibeam") }
            Button { m.markSelection(.highlight) } label: { Label("Highlight", symbol: "highlighter") }
            Button { m.markSelection(.underline) } label: { Label("Underline", symbol: "underline") }
            Button { m.markSelection(.strikeOut) } label: { Label("Strike", symbol: "strikethrough") }
            Button(role: .destructive) { m.redactSelection() } label: { Label("Redact", symbol: "rectangle.fill") }
        }
        .labelStyle(.iconOnly)
        .type(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .modifier(Floating())
        .padding(.bottom, 16)
    }

    private func place(_ color: UIColor) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        m.place(.text(t, color))
    }

    private func exportShare() {
        do {
            let data = try m.exportData()
            let u = FileManager.default.temporaryDirectory.appendingPathComponent(source.local.lastPathComponent)
            try data.write(to: u, options: .atomic)
            share = u
        } catch { self.error = error.localizedDescription }
    }

    private func saveMac(replace: Bool) async {
        guard let path = source.macPath else { return }
        saving = "Saving to \(link.macName)…"
        do {
            let data = try m.exportData()
            let dir = (path as NSString).deletingLastPathComponent
            let file = (path as NSString).lastPathComponent
            let base = (file as NSString).deletingPathExtension
            if replace { _ = try await link.call("trash", ["paths": [path]]) }
            let landed = try await link.upload(data, name: replace ? file : "\(base) (edited).pdf", to: dir) { _ in }
            m.dirty = false
            flash($toast, "Saved \((landed as NSString).lastPathComponent)")
        } catch { self.error = error.localizedDescription }
        saving = nil
    }

    private func saveMacNew() async {
        saving = "Saving to \(link.macName)…"
        do {
            let data = try m.exportData()
            let dir = (link.info?.home ?? "~") + "/Downloads"
            let landed = try await link.upload(data, name: source.local.lastPathComponent, to: dir) { _ in }
            m.dirty = false
            flash($toast, "Saved to Downloads as \((landed as NSString).lastPathComponent)")
        } catch { self.error = error.localizedDescription }
        saving = nil
    }
}

/// A bar that floats over the page.
struct Floating: ViewModifier {
    func body(content: Content) -> some View {
        let t = Skins.tokens, r = t.radius >= 12 ? 24 : t.radius
        content.background { RoundedRectangle(cornerRadius: r, style: .continuous).fill(t.surface).shadow(color: t.shadow, radius: 12, y: 6) }
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(t.line, lineWidth: max(1, t.border)))
    }
}

private struct ShareItem: Identifiable { let url: URL; var id: URL { url } }

// MARK: - Signature

struct SignatureSheet: View {
    var done: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var canvas = PKCanvasView()
    @State private var saved: UIImage? = SignatureStore.load()
    @State private var drawingNew = false

    var body: some View {
        SheetStack("Cancel") {
            VStack(spacing: 16) {
                if let saved, !drawingNew {
                    Image(uiImage: saved).resizable().scaledToFit().frame(maxHeight: 140).padding()
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                    Button { done(saved); dismiss() } label: { Text("Use This Signature") }
                        .buttonStyle(MainButton())
                    Button("Draw a new one") { drawingNew = true }
                } else {
                    SignaturePad(canvas: canvas)
                        .frame(height: 220)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.4)).frame(height: 1).padding(.horizontal, 24).padding(.bottom, 50) }
                    HStack {
                        Button("Clear") { canvas.drawing = PKDrawing() }
                        Spacer()
                        Button("Use") {
                            let d = canvas.drawing
                            guard !d.strokes.isEmpty else { return }
                            let img = d.image(from: d.bounds.insetBy(dx: -6, dy: -6), scale: 3)
                            SignatureStore.save(img)
                            done(img); dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
                Spacer()
            }
            .padding()
            .modifier(PageFrame(title: "Signature"))
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SignaturePad: UIViewRepresentable {
    let canvas: PKCanvasView
    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .black, width: 4)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        return canvas
    }
    func updateUIView(_ v: PKCanvasView, context: Context) {}
}

/// Your signature stays on this iPhone only.
enum SignatureStore {
    private static var url: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("signature.png")
    }
    static func load() -> UIImage? { UIImage(contentsOfFile: url.path) }
    static func save(_ img: UIImage) {
        try? img.pngData()?.write(to: url, options: [.atomic, .completeFileProtection])
    }
}

// MARK: - Pages

struct PagesSheet: View {
    @ObservedObject var model: PDFEditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?
    @State private var version = 0

    var body: some View {
        SheetStack("Done") {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 14)], spacing: 14) {
                    ForEach(0..<model.doc.pageCount, id: \.self) { i in
                        if let page = model.doc.page(at: i) {
                            VStack(spacing: 4) {
                                Image(uiImage: page.thumbnail(of: CGSize(width: 200, height: 260), for: .cropBox))
                                    .resizable().scaledToFit().frame(height: 130)
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(selected == i ? Color.phosphor : Color.stroke, lineWidth: selected == i ? 3 : 1))
                                Text("\(i + 1)").type(.caption.monospacedDigit())
                            }
                            .onTapGesture { selected = selected == i ? nil : i }
                        }
                    }
                }
                .padding()
                .id(version)
            }
            .modifier(PageFrame(title: "Pages", foot: AnyView(tools)))
        }
    }

    private var tools: some View {
        HStack(spacing: 0) {
            Group {
                BarIcon("back", "Move page earlier") { move(-1) }.disabled((selected ?? 0) == 0)
                BarIcon("forward", "Move page later") { move(1) }.disabled(selected == nil || selected! >= model.doc.pageCount - 1)
                BarIcon("rotate.right", "Rotate page") { rotate() }.disabled(selected == nil)
                BarIcon("dupes", "Duplicate page") { duplicate() }.disabled(selected == nil)
                BarIcon("add", "Add blank page") { blank() }
                BarIcon("trash", "Delete page") { delete() }.disabled(selected == nil || model.doc.pageCount <= 1)
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.ink)
    }

    private func changed() { version += 1; model.pagesChanged() }

    private func move(_ d: Int) {
        guard let i = selected, let p = model.doc.page(at: i) else { return }
        let j = i + d
        guard j >= 0, j < model.doc.pageCount else { return }
        model.doc.removePage(at: i)
        model.doc.insert(p, at: j)
        selected = j; changed()
    }
    private func rotate() {
        guard let i = selected, let p = model.doc.page(at: i) else { return }
        p.rotation = (p.rotation + 90) % 360; changed()
    }
    private func duplicate() {
        guard let i = selected, let p = model.doc.page(at: i)?.copy() as? PDFPage else { return }
        model.doc.insert(p, at: i + 1); selected = i + 1; changed()
    }
    private func blank() {
        let size = model.doc.page(at: 0)?.bounds(for: .mediaBox).size ?? CGSize(width: 612, height: 792)
        let img = UIGraphicsImageRenderer(size: size).image { c in UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: size)) }
        guard let p = PDFPage(image: img) else { return }
        let at = (selected ?? model.doc.pageCount - 1) + 1
        model.doc.insert(p, at: at); selected = at; changed()
    }
    private func delete() {
        guard let i = selected, model.doc.pageCount > 1 else { return }
        model.doc.removePage(at: i); selected = nil; changed()
    }
}
