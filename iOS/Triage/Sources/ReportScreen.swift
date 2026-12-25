import SwiftUI

// GPU, fans, and sensors; the camera and mic; crashes; and browsers. The computer sends a headline and sections of rows,
// some with a button, and this draws whatever comes: a new report on the computer needs nothing new here.

struct ReportR: Decodable {
    struct Act: Decodable { var id: String; var label: String; var ask: String; var danger: Bool? }
    /// "Over 90%": a choice on a row; picking one runs its id like a button. `on` draws a switch, and flipping it runs `flip`.
    struct Choice: Decodable, Identifiable { var id: String; var label: String }
    struct Pick: Decodable { var label: String; var value: String; var options: [Choice] }
    struct Row: Decodable, Identifiable {
        var id: String; var title: String; var sub: String?; var value: String?; var bar: Double?; var tone: String?; var act: Act?
        var on: Bool?; var flip: String?; var picks: [Pick]?
    }
    struct Section: Decodable { var title: String; var note: String?; var rows: [Row] }
    var headline: String; var tone: String?; var live: Double?; var sections: [Section]
}

struct ReportScreen: View {
    let id: String, title: String, help: String
    @EnvironmentObject var link: MacLink
    @State private var report: ReportR?
    @State private var asking: ReportR.Act?
    @State private var working: String?
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        List {
            Group {
                if !link.supports("toolReport") {
                    Text("Update Triage on the \(W.mac) to use this.").foregroundStyle(Color.quiet)
                } else if let r = report {
                    HStack(spacing: 10) {
                        Circle().fill(color(r.tone)).frame(width: 9, height: 9).accessibilityHidden(true)
                        Text(r.headline).font(.headline)
                    }
                    ForEach(Array(r.sections.enumerated()), id: \.offset) { _, s in
                        Section { ForEach(s.rows) { row($0) } } header: { Text(s.title).head() } footer: { Text(s.note ?? "").head() }
                    }
                } else {
                    HStack(spacing: 10) { ProgressView(); Text("Checking…").foregroundStyle(Color.quiet) }
                }
            }
            .listRowBackground(Color.glass700)      // the theme's card, not iOS gray
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .helpTip(help)
        .toolChrome(error: $error, toast: $toast)
        .refreshable { await load() }
        .confirmationDialog(asking?.ask ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { a in
            Button(a.label, role: a.danger == true ? .destructive : nil) { Task { await act(a) } }
        }
        .task {
            guard link.supports("toolReport") else { return }
            await load(first: true)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(report?.live ?? 0, 1)))
                if (report?.live ?? 0) > 0 { await load() }
            }
        }
    }

    private func load(first: Bool = false) async {
        do { if let r: ReportR = decode(try await link.call("toolReport", ["id": id], timeout: 60)) { report = r } }
        catch { if first, !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func act(_ a: ReportR.Act) async {
        working = a.id
        defer { working = nil }
        do {
            let d = try await link.call("reportAct", ["id": id, "act": a.id], timeout: 60)
            flash($toast, d["said"] as? String ?? "Done")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    private func color(_ t: String?) -> Color {
        switch t { case "bad": return .coral; case "warn": return .amber; case "ok": return .healthy; default: return .phosphor }
    }

    private func row(_ r: ReportR.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).font(.subheadline.weight(.semibold))
                    if let s = r.sub, !s.isEmpty { Text(s).font(.caption).foregroundStyle(r.tone == "warn" && (r.value ?? "").isEmpty ? Color.amber : Color.secondary) }
                }
                Spacer(minLength: 8)
                if let v = r.value, !v.isEmpty {
                    Text(v).font(.subheadline.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                        .foregroundStyle(r.tone == "bad" || r.tone == "warn" ? color(r.tone) : Color.primary)
                }
                if let on = r.on {
                    Toggle(r.title, isOn: Binding(get: { on }, set: { _ in Task { await act(.init(id: r.flip ?? "", label: r.title, ask: "")) } }))
                        .labelsHidden().disabled(working != nil || !link.canEdit)
                }
            }
            if let picks = r.picks, !picks.isEmpty {
                HStack(spacing: 10) {
                    ForEach(picks, id: \.label) { p in
                        Menu("\(p.label) \(p.value)") {
                            ForEach(p.options) { o in
                                Button { Task { await act(.init(id: o.id, label: o.label, ask: "")) } } label: {
                                    if o.label == p.value { Label(o.label, systemImage: "checkmark") } else { Text(o.label) }
                                }
                            }
                        }
                        .buttonStyle(.bordered).controlSize(.small).disabled(working != nil || !link.canEdit)
                    }
                }
            }
            if let b = r.bar { SizeBar(fraction: b, color: color(r.tone)) }
            if let a = r.act, link.canEdit {
                Button(working == a.id ? "Working…" : a.label) { if a.ask.isEmpty { Task { await act(a) } } else { asking = a } }
                    .buttonStyle(.bordered).controlSize(.small).disabled(working != nil)
            }
        }
        .accessibilityElement(children: r.act == nil && r.on == nil ? .combine : .contain)
    }
}
