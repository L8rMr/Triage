import SwiftUI

struct AppsScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var apps: [AppInfo] = []
    @State private var sort: String
    init(sort: String = "cpu") { _sort = State(initialValue: sort) }
    @State private var picked: AppInfo?
    @State private var confirm: (app: AppInfo, force: Bool)?
    @State private var error: String?
    @State private var toast: String?

    /// Biggest first, always: an order that no longer matched its numbers looked broken.
    private var sorted: [AppInfo] { ranked(apps) }
    private func ranked(_ a: [AppInfo]) -> [AppInfo] {
        sort == "cpu" ? a.sorted { $0.cpu > $1.cpu } : a.sorted { $0.memory > $1.memory }
    }

    /// The answer first: which app, and the button. (Not Triage itself: the computer keeps that open.)
    private var culprit: AppInfo? { ranked(apps).first { $0.system != true && $0.name != "Triage" } }
    private func culpritCard(_ a: AppInfo) -> some View {
        let cpu: String = Fmt.pct(a.cpu) + " of the processor", mem: String = Fmt.mem(a.memory) + " of memory"
        let line: String = sort == "cpu" ? "\(cpu) and \(mem)." : "\(mem) and \(cpu)."
        return Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(a.name) is using the most").font(.headline)
                Text(line).font(.subheadline).foregroundStyle(Color.quiet)
                if link.canEdit { Button("Quit \(a.name)") { confirm = (a, false) }.buttonStyle(MainButton()).padding(.top, 10) }
            }
            .padding(.vertical, 6)
            .listRowBackground(Color.glass700)
        }
    }

    private func appButton(_ a: AppInfo) -> some View {
        let can: Bool = link.canEdit && a.system != true
        return Button { if can { picked = a } } label: { row(a).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityHint(can ? "Quit or force quit it" : "")
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if can {
                    Button("Force Quit", role: .destructive) { confirm = (a, true) }
                    Button("Quit") { confirm = (a, false) }.tint(.amber)
                }
            }
            .contextMenu {
                if can {
                    Button { confirm = (a, false) } label: { Label("Quit \(a.name)", systemImage: "xmark.circle") }
                    Button(role: .destructive) { confirm = (a, true) } label: { Label("Force Quit", systemImage: "bolt.slash") }
                }
            }
    }

    private var list: some View {
        List {
            Section {
                Picker("Sort", selection: $sort) {
                    Text("Processor").tag("cpu")
                    Text("Memory").tag("mem")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            }
            if let a = culprit { culpritCard(a) }
            Section {
                ForEach(sorted) { a in
                    appButton(a)
                }
                .listRowBackground(Color.glass700)      // the theme's card, not iOS gray
            } header: { if link.canEdit { Text("Tap an app to quit it").font(.subheadline).textCase(nil).foregroundStyle(Color.quiet) } } footer: {
                if link.canEdit { Text("\(W.os) itself stays open.").head() } else {
                    Text("View only. Turn on Full control in Triage › \(W.phonePage) on your \(W.mac) to quit apps from here.").head()
                }
            }
        }
    }

    private var question: String {
        guard let c = confirm else { return "" }
        return (c.force ? "Force quit " : "Quit ") + c.app.name + " on " + link.macName + "?"
    }

    private var page: some View {
        list
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .scrollContentBackground(.hidden)
        .navigationTitle("Running Apps")
        .whose(Computers.display(link.macName))
        .task {
            // live while this screen is up
            while !Task.isCancelled {
                await load()
                if Demo.shot == "quit", confirm == nil, let a = apps.first(where: { $0.name == "Google Chrome" }) { confirm = (a, false) }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .refreshable { await load(rerank: true) }
        .onChange(of: sort) { _, _ in withAnimation(.snappy) { apps = ranked(apps) } }
        .themeBackdrop()
    }

    private var asking: some View {
        page
        .confirmationDialog(picked?.name ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible, presenting: picked) { a in
            Button("Quit") { quit(a, force: false) }
            Button("Force Quit", role: .destructive) { quit(a, force: true) }
        } message: { a in Text("Using \(Fmt.pct(a.cpu)) of the processor and \(Fmt.mem(a.memory)) of memory. Force Quit loses unsaved work.") }
        .confirmationDialog(question,
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible) {
            if let c = confirm {
                Button(c.force ? "Force Quit" : "Quit", role: .destructive) { quit(c.app, force: c.force) }
            }
        } message: {
            if confirm?.force == true { Text("Unsaved work in \(confirm?.app.name ?? "the app") will be lost.") }
        }
    }

    var body: some View {
        asking
        .alert("Couldn't do that", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
    }

    private func row(_ a: AppInfo) -> some View {
        HStack(spacing: 12) {
            Text(String(a.name.prefix(1)).uppercased())
                .font(.headline)
                .frame(width: 36, height: 36)
                .background(Color.phosphor.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .foregroundStyle(Color.phosphor)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).font(.body).lineLimit(1)
                Text(a.system == true ? "\(W.os) itself" : "\(a.processes ?? 1) process\((a.processes ?? 1) == 1 ? "" : "es")")
                    .font(.caption).foregroundStyle(Color.quiet)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                // the number you sorted by is the big one
                if sort == "mem" {
                    Text(Fmt.mem(a.memory)).font(.body.monospacedDigit())
                    Text("\(Fmt.pct(a.cpu)) CPU").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                } else {
                    Text(Fmt.pct(a.cpu)).font(.body.monospacedDigit())
                    Text(Fmt.mem(a.memory)).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                }
            }
        }
    }

    private func load(rerank: Bool = false) async {
        guard let d = try? await link.call("apps"), let list = d["apps"], let fresh: [AppInfo] = decode(list) else { return }
        if apps.isEmpty || rerank { apps = ranked(fresh); return }
        // update numbers in place, drop apps that quit, add new ones at the bottom
        let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var next = apps.compactMap { byID[$0.id] }
        let known = Set(next.map(\.id))
        next += ranked(fresh.filter { !known.contains($0.id) })
        apps = next
    }

    private func quit(_ a: AppInfo, force: Bool) {
        Task {
            do {
                _ = try await link.call("quitApp", ["id": a.id, "force": force])
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                // say it's quit once it really has: an app can stay open to ask about unsaved work
                toast = "Quitting \(a.name)…"
                for _ in 0..<5 {
                    try? await Task.sleep(for: .seconds(1.2))
                    await load()
                    if !apps.contains(where: { $0.id == a.id }) { break }
                }
                toast = apps.contains(where: { $0.id == a.id }) ? "\(a.name) is still open. It may be asking to save something." : "\(a.name) has quit"
                try? await Task.sleep(for: .seconds(2.5))
                toast = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
