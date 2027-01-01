import SwiftUI
import AppKit

// MARK: - The catalog of utilities

enum ToolID: String, CaseIterable, Identifiable, Hashable {
    case clean, tidy, clipboard, pdf, converter, rename, autopilot
    case diskmap, diskhealth, duplicates, forgotten, uninstaller
    case startup, network, ports, history, wifi, sound
    case guardian = "guard", sweep, stats, xray, live, rewind, exposure
    case sensors, privacy, crashes, browsers, alerts      // each one is a report: Reports.swift

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clean: return "Free Up Space"
        case .tidy: return "Tidy Downloads"
        case .clipboard: return "Clipboard"
        case .pdf: return "PDF Editor"
        case .converter: return "Converter"
        case .rename: return "Batch Rename"
        case .autopilot: return "Folder Autopilot"
        case .diskmap: return "Disk Map"
        case .diskhealth: return "Drive Health"
        case .duplicates: return "Duplicate Finder"
        case .forgotten: return "Forgotten Files"
        case .uninstaller: return "App Uninstaller"
        case .startup: return "Startup Items"
        case .network: return "Network by App"
        case .ports: return "Servers and Ports"
        case .history: return "Health History"
        case .wifi: return "Wi-Fi"
        case .sound: return "Sound Mixer"
        case .sensors: return "Temperatures and Fans"
        case .privacy: return "Camera and Mic"
        case .crashes: return "Crash History"
        case .browsers: return "Browser Cleanup"
        case .alerts: return "Alerts"
        case .guardian: return "Agent Guard"
        case .sweep: return "Secrets Sweep"
        case .stats: return "Your Stats"
        case .xray: return "Process X-Ray"
        case .live: return "Live Connections"
        case .rewind: return "Rewind"
        case .exposure: return "Exposure Map"
        }
    }

    var symbol: String {
        switch self {
        case .clean: return "externaldrive.badge.minus"
        case .tidy: return "tray.and.arrow.down"
        case .clipboard: return "doc.on.clipboard"
        case .pdf: return "doc.richtext"
        case .converter: return "arrow.triangle.2.circlepath"
        case .rename: return "character.cursor.ibeam"
        case .autopilot: return "wand.and.stars"
        case .diskmap: return "square.grid.3x3.square"
        case .diskhealth: return "stethoscope"
        case .duplicates: return "doc.on.doc"
        case .forgotten: return "clock.badge.questionmark"
        case .uninstaller: return "trash.square"
        case .startup: return "power"
        case .network: return "network"
        case .ports: return "server.rack"
        case .history: return "chart.xyaxis.line"
        case .wifi: return "wifi"
        case .sound: return "slider.vertical.3"
        case .sensors: return "fan"
        case .privacy: return "video"
        case .crashes: return "exclamationmark.triangle"
        case .browsers: return "globe"
        case .alerts: return "bell"
        case .guardian: return "lock.shield"
        case .sweep: return "magnifyingglass"
        case .stats: return "gauge.with.dots.needle.33percent"
        case .xray: return "eye"
        case .live: return "point.3.connected.trianglepath.dotted"
        case .rewind: return "clock.arrow.circlepath"
        case .exposure: return "dot.radiowaves.left.and.right"
        }
    }

    var blurb: String {
        switch self {
        case .clean: return "What could go, by size. The safe ones are ticked for you, and every clear can be undone."
        case .tidy: return "Sort loose downloads into folders by kind, with column filters."
        case .clipboard: return "Clipboard history, grab text from anywhere on screen, send it anywhere."
        case .pdf: return "Change text in place, sign, fill in forms, black out private parts, and rearrange pages. Works on scans too."
        case .converter: return "Images, PDFs, documents, audio, video, and data, converted in bulk."
        case .rename: return "Rename hundreds of files at once with patterns, numbers, and find and replace."
        case .autopilot: return "Rules that tidy folders by themselves."
        case .diskmap: return "What's biggest on your disk, as a map you can click into."
        case .diskhealth: return "How worn the drive is, how long it has been in use, its temperature, any errors, and a First Aid check."
        case .duplicates: return "Find files that are truly identical and keep just one."
        case .forgotten: return "Big files you haven't opened in a long time."
        case .uninstaller: return "Remove apps along with the files they leave behind."
        case .startup: return "Everything that launches at login or runs hidden in the background."
        case .network: return "Which apps are uploading and downloading right now."
        case .ports: return "Servers running on this Mac, the ports they use, and Docker containers, each with a way to stop it."
        case .history: return "Your Mac's heart rate over the last two weeks, and what was behind every busy stretch."
        case .wifi: return "Your current network, signal, and speed. Switch networks in a tap."
        case .sound: return "A volume slider for every app playing sound, and where the sound goes."
        case .sensors: return "How hard the graphics chip is working and for which app, fan speeds, and temperatures."
        case .privacy: return "Which app has your camera or mic on right now, and which ones had it before."
        case .crashes: return "What crashed or froze, when, and why, in plain words."
        case .alerts: return "Pick what to watch, like heat or a busy processor, and hear about it here and on every phone."
        case .live: return "Who every app is connected to, as it happens, and what's worth a second look."
        case .exposure: return "What on this Mac other devices and the internet can reach, what lets them in, and how to close it."
        case .rewind: return "What happened on this Mac, and when: while you were away, last night, or right before a crash."
        case .xray: return "Everything about one running process: what started it, who made it, and what it's doing."
        case .stats: return "What Triage has done for you, by day, week, month, and year."
        case .sweep: return "Finds passwords and keys left lying around in projects, command history, Downloads, and what AI agents wrote down."
        case .guardian: return "Rules for the AI agents on this Mac, a record of what they did, and a warning when something changes their settings."
        case .browsers: return "Clear cache and cookies browser by browser, and see which extensions can read every site."
        }
    }

    var route: Route {
        switch self {
        case .clean: return .clean
        case .tidy: return .tidy
        default: return .tool(self)
        }
    }

    @ViewBuilder var page: some View {
        switch self {
        case .clean: CleanView()
        case .tidy: TidyView()
        case .clipboard: ClipboardView()
        case .pdf: PDFEditorView()
        case .converter: ConverterView()
        case .rename: RenameView()
        case .autopilot: AutopilotView()
        case .diskmap: DiskMapView()
        case .diskhealth: DiskHealthView()
        case .duplicates: DuplicatesView()
        case .forgotten: ForgottenView()
        case .uninstaller: UninstallerView()
        case .startup: StartupView()
        case .network: NetworkView()
        case .ports: PortsView()
        case .history: HealthHistoryView()
        case .wifi: WiFiView()
        case .sound: SoundView()
        case .guardian: GuardView()
        case .sweep: SweepView()
        case .stats: StatsView()
        case .xray: XRayView()
        case .live: WiresView()
        case .rewind: RewindView()
        case .exposure: ExposureView()
        case .sensors, .privacy, .crashes, .browsers, .alerts: ReportView(tool: self)
        }
    }
}

// MARK: - Hub page

struct UtilitiesView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.narrow) private var narrow
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHead(title: "Tools") { FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 220) }
                if Skins.current.metrics.toolTile > 0 { down }
                else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: narrow ? 2 : 4), alignment: .leading, spacing: 20) {
                    ForEach(ToolGroup.all) { g in
                        let items = g.items.filter { query.isEmpty || TextFilter.matches($0.title + " " + $0.text + " " + ($0.tool?.blurb ?? ""), query) }
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                Heading(g.title).padding(.bottom, 8)
                                Hairline().padding(.bottom, 6)
                                ForEach(items) { ToolTile(item: $0) }
                            }
                        }
                    }
                }
                }
                if !query.isEmpty, !ToolGroup.all.contains(where: { $0.items.contains { TextFilter.matches($0.title + " " + $0.text + " " + ($0.tool?.blurb ?? ""), query) } }) {
                    Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.")
                }
            }
            .pagePad()
        }
    }

    /// The groups one under another, each in tiles across.
    private var down: some View {
        ForEach(ToolGroup.all) { g in
            let items = g.items.filter { query.isEmpty || TextFilter.matches($0.title + " " + $0.text + " " + ($0.tool?.blurb ?? ""), query) }
            if !items.isEmpty {
                Heading(g.title)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Skins.current.metrics.toolTile), spacing: Skins.current.metrics.gap, alignment: .top)], alignment: .leading, spacing: 6) {
                    ForEach(items) { ToolTile(item: $0) }
                }
            }
        }
    }
}

/// One tool: press it to open, drag it to the sidebar (or use its pin) to keep it there.
struct ToolTile: View {
    let item: ToolGroup.Item
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinnedRaw = "clean,tidy,clipboard,pdf"
    @State private var hover = false
    private var pinned: Bool { item.tool.map { pinnedRaw.split(separator: ",").contains(Substring($0.rawValue)) } ?? false }

    var body: some View {
        Skins.current.tile(TileParts(title: item.title, text: item.text, icon: item.icon, symbol: item.symbol, pinned: pinned, hover: hover))
            .contentShape(Rectangle())
            .onTapGesture { model.route = item.route }   // a tap, not a Button: Buttons swallow the mouse so drags never start
            .overlay(alignment: .topTrailing) {
                if hover, let t = item.tool, t != .clean {
                    Button { flip(t) } label: { Icon(pinned ? "pin.fill" : "pin").font(.ui(size: 11)).padding(6) }
                        .buttonStyle(.plain).foregroundStyle(pinned ? Theme.accent : Theme.ink2).iconHelp(pinned ? "Take it off the sidebar" : "Keep it in the sidebar")
                }
            }
            .onHover { hover = $0 }
            .draggable(FavoriteDrag.card(item.tool ?? .clean)) { Text(item.title).padding(8) }
            .help(item.tool?.blurb ?? item.text)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { model.route = item.route }
            .rightClick {
                Button("Open \(item.title)") { model.route = item.route }
                if let t = item.tool, t != .clean { Button(pinned ? "Take Off the Sidebar" : "Keep in the Sidebar") { flip(t) } }
            }
    }
    private func flip(_ t: ToolID) { if pinned { Favorites.remove(t.rawValue) } else { Favorites.add(t.rawValue) } }
}

/// Common page frame for every tool. With something to say (`finding`), that's the title and the tool's name sits above it.
struct ToolPage<Content: View, Trailing: View>: View {
    let tool: ToolID
    var subtitle: String? = nil
    var finding: String? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHead(kicker: finding == nil ? nil : tool.title, title: finding ?? tool.title, note: subtitle ?? tool.blurb, icon: tool.kit) { trailing }
            content
        }
        .pagePad()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension ToolPage where Trailing == EmptyView {
    init(tool: ToolID, subtitle: String? = nil, finding: String? = nil, @ViewBuilder content: () -> Content) {
        self.tool = tool
        self.subtitle = subtitle
        self.finding = finding
        self.trailing = EmptyView()
        self.content = content()
    }
}

// MARK: - Background work

/// Where slow work runs. Quick jobs (listing a folder, reading a plist) never wait behind
/// whole-disk scans, and big scans are limited to a few at a time so the Mac stays responsive.
enum Work {
    static let quick = DispatchQueue(label: "vitalos.quick", qos: .userInitiated, attributes: .concurrent)
    static let heavy: OperationQueue = {
        let q = OperationQueue()
        q.name = "vitalos.heavy"
        q.maxConcurrentOperationCount = 3
        q.qualityOfService = .utility
        return q
    }()

    /// Run blocking work off the Swift-concurrency pool and await the result.
    static func run<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in quick.async { c.resume(returning: work()) } }
    }
    static func runHeavy<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in heavy.addOperation { c.resume(returning: work()) } }
    }
}

// MARK: - Shell helper

enum Shell {
    /// Runs a tool with arguments and returns stdout. Never goes through a shell, so no quoting issues.
    @discardableResult
    static func run(_ path: String, _ args: [String], timeout: TimeInterval = 20) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else { return "" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        var data = Data()
        let done = DispatchSemaphore(value: 0)
        let handle = out.fileHandleForReading
        // A dedicated thread, never the shared pool: if the pool is busy, a pooled reader would never start
        // and every caller would hang until the timeout.
        let reader = Thread {
            data = handle.readDataToEndOfFile()
            done.signal()
        }
        reader.stackSize = 256 * 1024
        reader.start()
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            _ = done.wait(timeout: .now() + 2)
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func which(_ names: [String]) -> String? {
        names.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var hasGit: Bool {
        FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
            || FileManager.default.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/git")
    }

    static var supportDir: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Triage", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}

/// A table header row + rows, sharing the app's column look. Used by several utilities.
struct TableBox<Header: View, Rows: View>: View {
    let header: Header
    let rows: Rows
    let footer: String?

    init(footer: String? = nil, @ViewBuilder header: () -> Header, @ViewBuilder rows: () -> Rows) {
        self.footer = footer
        self.header = header()
        self.rows = rows()
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16).padding(.vertical, 6)
            Hairline(inset: 16)
            ScrollView { LazyVStack(spacing: 0) { rows }.padding(.vertical, 4) }
            if let footer {
                Hairline(inset: 16)
                Text(footer).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
        }
        .glass(12, .table, inset: 16)
    }
}
