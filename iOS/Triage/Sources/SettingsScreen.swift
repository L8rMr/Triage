import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var theme = ThemeModel.shared
    @AppStorage("device.name") private var deviceName = ""
    @AppStorage("heart.haptics") private var haptics = false
    @AppStorage("pulse.strength") private var strength = 2
    @AppStorage("remote.quality") private var quality = "balanced"
    @AppStorage("remote.sensitivity") private var sensitivity = 1.6
    @AppStorage("remote.mode") private var pointer = "trackpad"
    @AppStorage("remote.keyboard") private var keyboard = "mac"
    @AppStorage("connect.details") private var details = false
    @AppStorage("remote.clipAuto") private var clipAuto = true
    @AppStorage("remote.fingers") private var fingers = 3
    @AppStorage("remote.keyClicks") private var keyClicks = true
    @AppStorage("remote.autocorrect") private var autocorrect = true
    @AppStorage("remote.edgePan") private var edgePan = true
    @AppStorage("remote.smartScroll") private var smartScroll = true
    @ObservedObject private var alerts = AlertCenter.shared
    @ObservedObject private var pro = Pro.shared
    @State private var confirmForget = false
    @State private var note: String?

    var body: some View {
        Form {
            Section {
                NavigationLink { HowToScreen() } label: { Label("How to use Triage", systemImage: "questionmark.circle") }
            }
            ProSection()
            GetComputerSection()
            appearance
            CustomizeSections()
            Section {
                TextField("Name", text: $deviceName, prompt: Text(UIDevice.current.model))
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .onSubmit { Task { await Links.shared.rename(deviceName) } }
            } header: { Text("This iPhone") } footer: {
                Text("What your \(W.mac) calls this phone in its iPhone settings and activity log. iOS doesn't share the phone's real name with apps.")
            }
            Section {
                Toggle("Feel the pulse", isOn: $haptics)
                Picker("Strength", selection: $strength) {
                    Text("Soft").tag(0); Text("Medium").tag(1); Text("Strong").tag(2)
                }
                .pickerStyle(.segmented)
                Button("Feel it") { Pulse.beat(bpm: link.vitals?.bpm ?? 72) }
            } header: { Text("Heart") } footer: {
                Text("A lub-dub tap for every beat of your \(W.mac)'s heart while the monitor is on screen. It beats harder when the \(W.mac) is working hard.")
            }
            if pro.isUnlocked { aiAlerts } else { Section("AI alerts") { ProLocked(feature: "AI alerts").frame(maxWidth: .infinity) } }
            remote
            connection
            Section {
                NavigationLink { ConnectionLogScreen() } label: { Label("Connection Log", systemImage: "clock.arrow.circlepath") }
            } header: { Text("Connection log") } footer: {
                Text("Every time this phone connects, each way in it tries, why one fails, and when it drops, for every \(W.mac). Copy it to send when something won't connect.")
            }
            Section {
                ForEach(ContactKind.all, id: \.kind) { k in
                    Button { k.open() } label: { Label(k.title, systemImage: k.symbol) }
                }
            } header: { Text("Talk to the developer") } footer: {
                Text("Opens an email to hello@triage.fyi with the app version filled in. It goes straight to the person who makes Triage.")
            }
            Section("About") {
                LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
            }
        }
        .scrollContentBackground(.hidden)
        .themeBackdrop()
        .navigationTitle("Settings")
        .helpTip("How the phone talks to the \(W.mac), how it looks, and how the remote feels. Theme changes reach the widgets too.")
        .overlay(alignment: .bottom) { Toast(text: note) }
        .confirmationDialog("Forget \(link.macName)?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) { link.forgetMac() }
        } message: { Text("You'll need a new code from the \(W.mac) to connect again.") }
    }

    // MARK: AI alerts

    private var aiAlerts: some View {
        Section {
            switch alerts.allowed {
            case .none:
                Button("Turn on AI alerts") { Task { await alerts.ask() } }
            case .some(true):
                Toggle("AI alerts", isOn: $alerts.enabled)
            case .some(false):
                Button("Allow notifications in iOS Settings") {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                }
            }
            if !alerts.cloudNote.isEmpty { Text(alerts.cloudNote).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("AI alerts") } footer: {
            Text("When an AI agent on your computer needs you (a sign-in, a payment, an Allow button), it runs `triage notify` and this iPhone shows an alert. Tap it to open that computer's screen. Set up the command in Triage's Settings on the computer, under iPhone. With Triage closed, alerts come through your iCloud.")
        }
        .task { await alerts.refresh() }
    }

    // MARK: Appearance

    private var appearance: some View {
        Section {
            Button { withAnimation { theme.choice = "mac" } } label: {
                HStack(spacing: 12) {
                    Swatch(p: theme.macPalette)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Match \(W.mac)").foregroundStyle(.primary)
                        Text("Now \(theme.macPalette.name). Changes when the \(W.mac)'s does.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if theme.followsMac { Image(systemName: "checkmark").foregroundStyle(Color.phosphor) }
                }
            }
            .accessibilityAddTraits(theme.followsMac ? .isSelected : [])
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 12) {
                ForEach(Palette.all) { p in
                    let on = !theme.followsMac && theme.choice == p.id
                    Button { withAnimation { theme.choice = p.id } } label: {
                        VStack(spacing: 6) {
                            Swatch(p: p, big: true)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.primary : .clear, lineWidth: 3))
                                .overlay(alignment: .topTrailing) {
                                    // a checkmark too, not just a colored ring (the ring alone vanishes on some themes)
                                    if on {
                                        Image(systemName: "checkmark.circle.fill").font(.body.weight(.bold))
                                            .symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.black).padding(4)
                                    }
                                }
                            Text(p.name).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                            Text(p.era).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(p.name) theme, \(p.era)")
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 6)
            if !theme.followsMac && theme.choice != theme.macThemeID && link.canEdit {
                Button {
                    Task {
                        _ = try? await link.call("setTheme", ["id": theme.choice])
                        flash("\(link.macName) is wearing \(theme.palette.name) too")
                    }
                } label: { Label("Use \(theme.palette.name) on the \(W.mac) too", systemImage: W.symbol) }
            }
        } header: { Text("Theme") } footer: {
            Text("Follow the \(W.mac), or give the phone its own look. Each device keeps its own choice.")
        }
    }

    // MARK: Remote desktop

    private var remote: some View {
        Section {
            Picker("Picture", selection: $quality) {
                Text("Fastest").tag("fast"); Text("Balanced").tag("balanced"); Text("Sharpest").tag("sharp")
            }
            Picker("Pointer", selection: $pointer) {
                Label("Cursor", systemImage: "cursorarrow").tag("trackpad")
                Label("Finger", systemImage: "hand.point.up.left").tag("touch")
            }
            Picker("Keyboard", selection: $keyboard) {
                Label("\(W.mac) keyboard", systemImage: "keyboard").tag("mac")
                Label("iPhone keyboard", systemImage: "character.cursor.ibeam").tag("iphone")
            }
            VStack(alignment: .leading) {
                Text("Trackpad speed")
                Slider(value: $sensitivity, in: 0.6...3.2) { Text("Speed") } minimumValueLabel: { Image(systemName: "tortoise") } maximumValueLabel: { Image(systemName: "hare") }
            }
            Toggle("Key clicks on the \(W.mac) keyboard", isOn: $keyClicks)
            Toggle("Autocorrect on the \(W.mac) keyboard", isOn: $autocorrect)
            Toggle("When zoomed in, scroll with the pointer", isOn: $edgePan)
            Toggle("Smart scrolling", isOn: $smartScroll)
            Picker("Swipe gestures", selection: $fingers) {
                Text("3 fingers, like a \(W.mac)").tag(3)
                Text("4 fingers (iOS Zoom on)").tag(4)
            }
            Toggle("Copy from \(W.mac) to iPhone automatically", isOn: $clipAuto)
            DisclosureGroup("Trackpad gestures") {
                VStack(alignment: .leading, spacing: 6) {
                    gesture("Tap", "Click")
                    gesture("Two-finger tap", "Right-click")
                    gesture("Two-finger drag", "Scroll")
                    gesture("Hold, then drag", "Drag and select")
                    gesture("Pinch", "Zoom in or out")
                    gesture("\(fingers)-finger swipe up", "Mission Control")
                    gesture("\(fingers)-finger swipe down", "App Exposé")
                    gesture("\(fingers)-finger swipe sideways", "Switch Spaces")
                    if fingers == 3 {
                        gesture("4-finger swipe sideways", "Next or previous display")
                        gesture("4-finger swipe down", "Show desktop")
                    }
                }
                .font(.callout)
            }
        } header: { Text("Remote desktop") } footer: {
            Text("Cursor: your finger moves the pointer and a tap clicks where it is. Finger: tap right where you want to click. The trackpad under the screen always works like a trackpad. Both switches are also on the remote screen itself. Smart scrolling: in Finger mode over a web page or list, one finger scrolls it like on iPhone (hold, then drag to select). If three-finger swipes zoom the iPhone instead, iOS Zoom is on (Settings › Accessibility › Zoom): turn it off or pick 4 fingers here. Fastest favors smooth motion, Sharpest favors crisp text. On iPhone Duo, half-fold it like a laptop for a screen up top and a keyboard and trackpad below.")
        }
    }

    private func gesture(_ g: String, _ does: String) -> some View {
        HStack { Text(g); Spacer(); Text(does).foregroundStyle(.secondary) }
    }

    // MARK: Connection

    private var connection: some View {
        Section {
            LabeledContent("\(W.mac)", value: link.macName)
            LabeledContent("Access", value: link.canEdit ? "Full control" : "View only")
            // "Internet (QUIC)" and friends only with Details on; otherwise just where it's coming from
            LabeledContent("Connected over", value: link.route.isEmpty ? "Wi-Fi"
                           : details || !link.route.hasPrefix("Internet") ? link.route : "Internet")
            if let away = link.worksAway { ReachVerdict(away: away) }
            Toggle(isOn: Binding(get: { link.vitals?.keepAwake ?? false }, set: { on in
                Task { try? await link.setKeepAwake(on) }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stay reachable")
                    Text("\(link.macName) never sleeps, so you can always get in. Its screen still turns off.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle("Show connection details", isOn: $details)
            Button("Disconnect") { link.disconnect() }
            Button("Forget this \(W.mac)", role: .destructive) { confirmForget = true }
        } header: { Text("Connection") } footer: {
            Text("At home the phone finds the \(W.mac) on Wi-Fi. Away, it connects straight to it through your router, switching between Wi-Fi and cellular on its own. Nothing in between. Turn on Stay reachable so it's never asleep when you need it. Change what the phone may do in Triage › Settings › iPhone on the \(W.mac).")
        }
    }

    private func flash(_ s: String) {
        note = s
        Task { try? await Task.sleep(for: .seconds(2)); if note == s { note = nil } }
    }
}

/// A tiny preview of a theme: its background, a card and the accent.
struct Swatch: View {
    let p: Palette
    var big = false
    var body: some View {
        let w: CGFloat = big ? 92 : 40, h: CGFloat = big ? 58 : 28
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: big ? 12 : 7).fill(p.bg)
            RoundedRectangle(cornerRadius: big ? 6 : 3).fill(p.card)
                .frame(width: w * 0.6, height: h * 0.45)
                .overlay(RoundedRectangle(cornerRadius: big ? 6 : 3).stroke(p.stroke, lineWidth: 0.5))
                .padding(big ? 8 : 4)
            Circle().fill(p.accent).frame(width: big ? 12 : 7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(big ? 8 : 4)
        }
        .frame(width: w, height: h)
        .overlay(RoundedRectangle(cornerRadius: big ? 12 : 7).stroke(Color.primary.opacity(0.12)))
        .environment(\.colorScheme, p.scheme ?? .light)
    }
}


/// Settings › Connection Log.
struct ConnectionLogScreen: View {
    @ObservedObject private var log = ConnLog.shared
    @State private var filter = "all"
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM d, h:mm:ss a"; return f }()

    private var shown: [ConnLog.Entry] {
        switch filter {
        case "trouble": return log.all.filter(\.trouble)
        case "connects": return log.all.filter { $0.text.hasPrefix("Connected") || $0.text == "Disconnected" }
        default: return log.all
        }
    }

    var body: some View {
        Form {
            Picker("Show", selection: $filter) {
                Text("Everything").tag("all"); Text("Connects").tag("connects"); Text("Failed connections").tag("trouble")
            }
            .pickerStyle(.segmented)
            Section {
                if shown.isEmpty { Text(filter == "trouble" ? "No failed connections" : "Nothing yet").foregroundStyle(.secondary) }
                ForEach(shown) { e in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text).font(.callout.weight(.medium)).foregroundStyle(e.trouble ? Color.coral : Color.primary)
                        Text([e.computer, Self.fmt.string(from: e.t)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("\(shown.count) of the last \(log.all.count) events") }
        }
        .scrollContentBackground(.hidden)
        .themeBackdrop()
        .navigationTitle("Connection Log")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Copy") { UIPasteboard.general.string = log.text(shown).isEmpty ? "(empty)" : log.text(shown) }
                Button("Clear", role: .destructive) { log.clear() }
            }
        }
    }
}


/// Settings › Talk to the developer: an email, already addressed and labeled, with the version and iOS filled in.
struct ContactKind {
    let kind: String, title: String, symbol: String, prompt: String
    static let all = [
        ContactKind(kind: "feedback", title: "Send feedback", symbol: "bubble.left.and.text.bubble.right", prompt: "What's on your mind:"),
        ContactKind(kind: "feature request", title: "Request a feature", symbol: "sparkles", prompt: "I wish Triage could:"),
        ContactKind(kind: "question", title: "Ask a question", symbol: "questionmark.circle", prompt: "My question:"),
        ContactKind(kind: "problem report", title: "Report a problem", symbol: "exclamationmark.bubble", prompt: "What happened, and what you expected:"),
    ]
    func open() {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let body = "\(prompt)\n\n\n—\nTriage \(v) for iPhone · iOS \(UIDevice.current.systemVersion)"
        var c = URLComponents(); c.scheme = "mailto"; c.path = "hello@triage.fyi"
        c.queryItems = [URLQueryItem(name: "subject", value: "Triage \(kind)"), URLQueryItem(name: "body", value: body)]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}


/// Settings › Colors, and Show and hide: this phone only.
struct CustomizeSections: View {
    @ObservedObject private var theme = ThemeModel.shared
    static let homeTiles = [("heart", "Heart rate"), ("storage", "Storage"), ("memory", "Memory"), ("battery", "Battery"),
                            ("screentime", "Screen time"), ("heartday", "Heart rate today"), ("uptime", "Uptime"),
                            ("computer", "About the \(W.mac)"), ("hungry", "Hungriest apps")]
    static var tools: [(String, [String])] {
        [("Everyday", ["PDF Editor", "Converter", "Batch Rename", "Clipboard", "Tidy Downloads", "Folder Autopilot", "Wi-Fi", "Sound Mixer"]),
         ("Make room", ["Free Up Space", "Disk Map", "Duplicate Finder", "Forgotten Files", "App Uninstaller"]),
         ("Fix a slow \(W.mac)", ["Heart monitor", "Apps", "Health History", "Startup Items", "Network by App", "Servers & Ports", "Drive Health"])]
    }

    @State private var colorsOpen = false
    @State private var showOpen = false

    var body: some View {
        Section {
            // folded away until you want them
            DisclosureGroup(isExpanded: $colorsOpen) {
                ForEach(ColorKind.allCases) { k in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(k.title)
                        Text(k.blurb).font(.caption).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                let cur = theme.colors[k.rawValue]
                                Button { theme.setColor(k.rawValue, nil) } label: {
                                    Text("A").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                        .frame(width: 32, height: 32)
                                        .overlay(Circle().strokeBorder(cur == nil ? Color.primary : Color.secondary.opacity(0.4), lineWidth: cur == nil ? 2 : 1))
                                }
                                .accessibilityLabel("\(k.title): theme color")
                                ForEach(swatchHexes, id: \.self) { h in
                                    Button { theme.setColor(k.rawValue, h) } label: {
                                        Circle().fill(Palette.hex(UInt32(h, radix: 16) ?? 0)).frame(width: 32, height: 32)
                                            .overlay(Circle().strokeBorder(cur == h ? Color.primary : Color.secondary.opacity(0.4), lineWidth: cur == h ? 3 : 1))
                                    }
                                    .accessibilityLabel("\(k.title): color \(h)")
                                    .accessibilityAddTraits(cur == h ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
            } label: {
                LabeledContent("Button colors", value: theme.colors.isEmpty ? "Theme's own" : "Your colors")
            }
            DisclosureGroup(isExpanded: $showOpen) {
                Text("Home").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(Self.homeTiles, id: \.0) { id, title in
                    Toggle(title, isOn: Binding(get: { theme.shown("home.\(id)") }, set: { theme.setShown("home.\(id)", $0) }))
                }
                ForEach(Self.tools, id: \.0) { section, names in
                    Text("Tools · \(section)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6)
                    ForEach(names, id: \.self) { n in
                        Toggle(n, isOn: Binding(get: { theme.shown("tool.\(n)") }, set: { theme.setShown("tool.\(n)", $0) }))
                    }
                }
            } label: {
                LabeledContent("Show and hide", value: theme.hidden.isEmpty ? "Everything shown" : "\(theme.hidden.count) hidden")
            }
        } header: { Text("Customize") } footer: {
            Text("Pick one color for every button, or one for each kind (A puts back the theme's own), and hide what you don't use. Only this phone changes.")
        }
    }
}
