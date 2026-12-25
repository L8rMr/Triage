import SwiftUI
import Darwin

/// Before there's a Mac: a flat line looking for a pulse.
struct ConnectView: View {
    @ObservedObject var browser: MacBrowser
    @ObservedObject private var cloud = CloudDirectory.shared
    @EnvironmentObject var link: MacLink
    @State private var code = ""
    @AppStorage("device.name") private var phoneName = ""
    @State private var address = UserDefaults.standard.string(forKey: "link.lastAddress") ?? ""
    @State private var showAddress = false
    @FocusState private var codeFocused: Bool
    @State private var phoneFiles = false
    @State private var scanning = false
    /// The raw story (each way tried, the countdown, transport names): for when something's wrong and you want to know why.
    @AppStorage("connect.details") private var details = false

    /// Nothing found, and nothing ever paired: this is somebody's first minute with Triage.
    private var brandNew: Bool {
        guard case .idle = link.phase else { return false }
        return lanMacs.isEmpty && awayMacs.isEmpty && link.rememberedMac == nil && Links.shared.all.count <= 1 && Computers.all.isEmpty
    }

    var body: some View {
        if brandNew { welcome } else { finding.fullScreenCover(isPresented: $phoneFiles) { PhoneOnlyFiles { phoneFiles = false } } }
    }

    // MARK: The first minute

    @State private var slow = false
    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(Color.primary.opacity(0.16)).frame(height: 2).padding(.top, 36).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    Headline("Your computer, in your pocket")
                    Text("See how it's doing, fix it, and use it from anywhere.").foregroundStyle(Color.quiet)
                }
                .padding(.horizontal, 24).padding(.top, 32)
                VStack(alignment: .leading, spacing: 18) {
                    step(1, Text("On your Mac or PC, go to ") + Text(GetComputer.short).fontWeight(.semibold).foregroundStyle(Color.phosphor))
                    step(2, Text("Open Triage there, then choose Settings › iPhone, or Phone on a PC"))
                    step(3, Text("Turn on access, and come back here"))
                }
                .padding(.horizontal, 24).padding(.top, 28)
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(PathWatch.shared.onWiFi ? "Looking on this Wi-Fi…" : "Join the same Wi-Fi as your computer to pair").font(.subheadline).foregroundStyle(Color.quiet)
                }
                .padding(.horizontal, 24).padding(.top, 28)
                if slow {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Don't see it yet?").font(.headline)
                        ForEach(["Is Triage open on the computer?", "Is access turned on there, on that same page?", "Are both on the same Wi-Fi? Guest networks keep devices apart.", "Is a VPN on? Try with it off."], id: \.self) { Text("• " + $0) }
                    }
                    .font(.subheadline).padding(.horizontal, 24).padding(.top, 18).transition(.opacity)
                }
                addressField.padding(.horizontal, 24).padding(.top, 14)
            }
            .frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
        }
        .task { try? await Task.sleep(for: .seconds(20)); withAnimation(.easeOut) { slow = true } }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                ShareLink(item: GetComputer.url, subject: Text(GetComputer.subject), message: Text("Triage for Mac and PC")) { Text("Send Me the Link") }.buttonStyle(MainButton())
                Button("Try a Sample Mac") { link.startDemo() }.buttonStyle(MainButton(kind: .soft)).accessibilityHint("Shows Triage with made-up numbers, no computer needed")
                HStack {
                    Button("Type its address") { withAnimation(.snappy) { showAddress.toggle() } }
                    Spacer()
                    Button("Need help?") { ContactKind.open() }
                }
                .font(.subheadline).frame(minHeight: 44)
            }
            .padding(.horizontal, 24).padding(.top, 8)
            .frame(maxWidth: 560)
            .background { ThemeBackdrop().ignoresSafeArea() }
        }
    }

    private func step(_ n: Int, _ t: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.subheadline.weight(.bold)).foregroundStyle(Color.phosphor).frame(width: 28, height: 28).background(Color.glass700, in: Circle())
            t.fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var addressField: some View {
        if showAddress {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("192.168.1.20", text: $address)
                        .keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder).onSubmit { connectAddress() }
                    Button("Connect") { connectAddress() }.buttonStyle(.bordered).disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text("Triage on the computer shows its address on the page where you turned on access.").font(.footnote).foregroundStyle(Color.quiet)
            }
        }
    }

    // MARK: Finding a computer you know

    private var finding: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    ECGView(bpm: isConnecting ? 72 : 0, color: .phosphor, flat: !isConnecting, plain: true)
                        .frame(height: 120)
                        .padding(.horizontal, -20)
                    Text(title).font(.title2.weight(.bold))
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.quiet).multilineTextAlignment(.center)
                }
                .padding(.top, 30)

                switch link.phase {
                case .needsCode(let wrong): codeEntry(wrong: wrong)
                case .failed(let why): failed(why)
                case .connecting: connecting
                default: macList
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Text("Triage \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")")
                .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary).padding(.bottom, 4)
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(.snappy, value: link.phase)
    }

    /// Bonjour can remember a Mac after you've left the Wi-Fi: only list it while actually on Wi-Fi.
    private var lanMacs: [FoundMac] { PathWatch.shared.onWiFi ? browser.macs : [] }

    /// Reachable from anywhere (a saved card or iCloud) but not on this Wi-Fi.
    private var awayMacs: [CloudMac] { cloud.macs.filter { m in !lanMacs.contains { $0.id == m.name } } }

    private var isConnecting: Bool {
        if case .connecting = link.phase { return true }
        if case .needsCode = link.phase { return true }
        return false
    }

    private var title: String {
        switch link.phase {
        case .connecting(let n): return "Connecting to \(n)"
        case .needsCode: return "Type the code on your \(W.mac)"
        case .failed: return otherWiFi != nil ? "On a different Wi-Fi" : "Can't reach \(shownName) from here"
        default: return lanMacs.isEmpty && awayMacs.isEmpty ? "Looking for your computer" : "Pick your computer"
        }
    }

    private var subtitle: String {
        switch link.phase {
        case .needsCode: return link.pairAllowed ? "Scan the code on \(link.macName)'s screen, or type its six digits."
            : "Click Allow on \(link.macName) if it asks, then type the six digits it shows."
        case .failed: return plainCause

        default:
            if !awayMacs.isEmpty { return "Your computers, here on Wi-Fi or from anywhere." }
            return lanMacs.isEmpty
                ? "Open Triage on your Mac or PC and turn on Settings › iPhone, or Phone on a PC. Pair once on the same Wi-Fi; after that it works from anywhere your router allows. Triage checks this for you."
                : "Computers on this Wi-Fi running Triage."
        }
    }

    /// The computer this attempt was for, by name when the phone knows it.
    private var targetName: String {
        if !link.macName.isEmpty { return link.macName }
        return link.rememberedMac ?? "your \(W.mac)"
    }
    /// The same, as it reads on screen (your nickname, or the tidied name).
    private var shownName: String {
        link.macName.isEmpty && link.rememberedMac == nil ? targetName : Computers.display(targetName)
    }

    /// The computer's network ("192.168.68.x") when this phone is on some other Wi-Fi: said first and plainly,
    /// because it's the commonest reason and the easiest to fix.
    private var otherWiFi: String? {
        guard PathWatch.shared.onWiFi, let theirs = cloud.macs.first(where: { $0.name == targetName })?.lan else { return nil }
        if lanMacs.contains(where: { $0.id == targetName }) { return nil }
        return OtherWiFi.differs(theirs)
    }

    /// One likely cause in plain words, from what the phone can see and what the computer last said about its doors.
    private var plainCause: String {
        let entry = cloud.macs.first { $0.name == targetName }
        let doors = entry?.doors ?? ""
        if lanMacs.contains(where: { $0.id == targetName }) {
            return "It's on this Wi-Fi but didn't answer. Check that iPhone access is on in \(W.phonePage) on the \(W.mac)."
        }
        if let net = otherWiFi {
            let closed = doors.contains("UDP none") && doors.contains("TCP none")
            return "This iPhone and \(shownName) (\(net)) are on different Wi-Fi networks. Put them on the same one"
                + (closed ? "." : ", or switch the iPhone to cellular.")
        }
        if entry?.vpn == true {
            return "\(shownName) is on a VPN (a company VPN, say). Most work VPNs block connections coming in, so pause the VPN on \(shownName) and try again."
        }
        if PathWatch.shared.vpn {
            return "This iPhone has a VPN on. A company VPN often won't let it reach computers at home. Pause the VPN, or connect on the same Wi-Fi as \(shownName)."
        }
        if PathWatch.shared.onWiFi, let theirs = entry?.lan, let net = OtherWiFi.differs(theirs) {
            let closed = doors.contains("UDP none") && doors.contains("TCP none")
            return "Your iPhone is on a different Wi-Fi than \(shownName) (it's on \(net)). Join the same Wi-Fi as \(shownName)"
                + (closed ? ". Its router doesn't let outside connections in yet, so that's the only way in for now." : ", or turn off Wi-Fi to try over cellular.")
        }
        if doors.contains("UDP none") && doors.contains("TCP none") {
            return "Your router doesn't let outside connections in yet, so it only works on home Wi-Fi. Fix it on your \(W.mac): \(W.phonePage)."
        }
        if !PathWatch.shared.onWiFi {
            return "It may be asleep, or Triage isn't open on it. Turn on Stay reachable in Triage on the \(W.mac) so it's always ready."
        }
        return "Make sure your \(W.mac) is awake with Triage open and iPhone access on in \(W.phonePage)."
    }

    private var macList: some View {
        VStack(spacing: 12) {
            BackToLive()
            ForEach(lanMacs) { mac in
                Button { if let l = Links.shared.link(for: mac.id), l !== link { Links.shared.select(l) } else { link.connect(mac) } } label: {
                    Card {
                        HStack(spacing: 14) {
                            Image(systemName: mac.os == "windows" ? "pc" : "laptopcomputer").font(.title2).foregroundStyle(Color.phosphor)
                                .frame(width: 44, height: 44)
                                .background(Color.phosphor.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mac.id).font(.headline)
                                Text("\(mac.os == "windows" ? "PC" : "Mac") · \(mac.id == link.rememberedMac ? "paired" : "tap to pair")").font(.caption).foregroundStyle(Color.quiet)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            ForEach(awayMacs) { mac in
                Button { if let l = Links.shared.link(for: mac.name), l !== link { Links.shared.select(l) } else { link.connect(anywhere: mac, lan: lanMacs) } } label: {
                    Card {
                        HStack(spacing: 14) {
                            Image(systemName: mac.os == "windows" ? "pc" : mac.fromCloud ? "icloud" : "laptopcomputer").font(.title2).foregroundStyle(Color.phosphor)
                                .frame(width: 44, height: 44)
                                .background(Color.phosphor.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mac.name).font(.headline)
                                Text("\(mac.os == "windows" ? "PC" : "Mac") · \(mac.fromCloud ? "through iCloud" : "from anywhere") · seen \(mac.seen.formatted(.relative(presentation: .named)))")
                                    .font(.caption).foregroundStyle(Color.quiet)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if lanMacs.isEmpty && awayMacs.isEmpty {
                ProgressView().padding(.top, 8)
                Text(cloud.status.isEmpty ? (PathWatch.shared.onWiFi ? "Looking on this Wi-Fi…" : "Looking for your computers…") : cloud.status)
                    .font(.caption).foregroundStyle(Color.quiet).multilineTextAlignment(.center)
                if !PathWatch.shared.onWiFi {
                    Text("On cellular? Check Settings › Cellular › Triage is switched on.")
                        .font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                }
            }
            // never paired a computer: maybe it doesn't have Triage yet
            if lanMacs.isEmpty && awayMacs.isEmpty && link.rememberedMac == nil && Links.shared.all.count <= 1 {
                GetComputerCard().padding(.top, 6)
            }
            addressEntry.padding(.top, 6)
            if link.rememberedMac != nil { Button("Files on this \(UIDevice.current.model)") { phoneFiles = true }.frame(minHeight: 44) }
            if !link.notes.isEmpty { detailsCard(nil).padding(.top, 10) }
            if case .failed = link.phase, awayMacs.isEmpty, !cloud.status.isEmpty {
                Text(cloud.status).font(.caption).foregroundStyle(Color.quiet).multilineTextAlignment(.center)
            }
        }
    }

    private func codeEntry(wrong: Bool) -> some View {
        VStack(spacing: 16) {
            ZStack {
                // the real field, invisible; the boxes just draw what's in it
                TextField("Pairing code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .focused($codeFocused)
                    .opacity(0.01)
                    .accessibilityLabel("Pairing code, 6 digits")
                    .accessibilityHint("Type the code \(link.macName) is showing")
                    .onChange(of: code) { _, v in
                        let digits = String(v.filter(\.isNumber).prefix(6))
                        if digits != v { code = digits }
                        if digits.count == 6 {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            link.submit(code: digits)
                        }
                    }
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        let ch = i < code.count ? String(code[code.index(code.startIndex, offsetBy: i)]) : ""
                        Text(ch)
                            .font(.system(size: 30, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.phosphor)
                            .frame(width: 44, height: 58)
                            .background(Color.glass700, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(i == code.count ? Color.phosphor : Color.stroke.opacity(0.5), lineWidth: i == code.count ? 2 : 1))
                        if i == 2 { Spacer().frame(width: 6) }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { codeFocused = true }
                .accessibilityHidden(true)          // the field above speaks for the boxes
            }
            // iOS won't tell apps the phone's real name, so ask once, right where it matters
            VStack(alignment: .leading, spacing: 6) {
                Text("Call this phone").font(.caption.weight(.semibold)).foregroundStyle(Color.quiet)
                TextField("Call this phone", text: $phoneName, prompt: Text(UIDevice.current.model))
                    .textInputAutocapitalization(.words)
                    .padding(10)
                    .background(Color.glass700, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("Your \(W.mac) shows this name in its settings and activity log.").font(.caption2).foregroundStyle(Color.quiet)
            }
            .frame(maxWidth: 300)
            if link.pairAllowed {      // the computer is showing a QR (older computers only show digits)
                Button { codeFocused = false; scanning = true } label: { Label("Scan the code instead", systemImage: "qrcode.viewfinder") }
                    .buttonStyle(.bordered)
            }
            if let why = link.scanNote {
                Label(why, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.coral).multilineTextAlignment(.center)
            } else if wrong {
                Label("That code didn't match. Try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.coral)
            }
            Button("Cancel") { link.disconnect(); code = "" }.foregroundStyle(Color.quiet).frame(minHeight: 44)
        }
        .sheet(isPresented: $scanning) { PairScanner { link.submit(qr: $0) } }
        .onAppear { code = ""; codeFocused = true }
        .onChange(of: wrong) { _, w in
            if w { code = ""; UINotificationFeedbackGenerator().notificationOccurred(.error) }
        }
    }

    private func failed(_ why: String) -> some View {
        VStack(spacing: 14) {
            if otherWiFi == nil, PathWatch.shared.vpn {
                Label("A VPN is on, and it may be blocking the way. Pause it, or connect on home Wi-Fi.", systemImage: "lock.shield")
                    .font(.footnote).foregroundStyle(Color.quiet).multilineTextAlignment(.leading)
                    .padding(12).background(Color.glass700, in: RoundedRectangle(cornerRadius: 12))
            }
            Button("Try again") { link.disconnect() }
                .buttonStyle(MainButton(wide: false))
            Button("Files on this \(UIDevice.current.model)") { phoneFiles = true }.frame(minHeight: 44)
            detailsCard(why)
        }
    }

    /// Live: what's happening in plain words, the exact step underneath, the four stages ticked off, and the clock.
    private var connecting: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                ProgressView()
                Text(plainStep).font(.callout.weight(.semibold)).multilineTextAlignment(.leading)
                    .contentTransition(.opacity).animation(.snappy, value: link.step)
            }
            stages
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let t = Int(ctx.date.timeIntervalSince(link.startedAt))
                let left = max(Int(MacLink.giveUpAfter) - t, 0)
                VStack(spacing: 6) {
                    ProgressView(value: min(Double(t) / MacLink.giveUpAfter, 1)).tint(.phosphor).frame(maxWidth: 240)
                    Text("\(t) s · gives up in \(left) s").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                }
            }
            detailsCard(nil)
            Button("Cancel") { link.disconnect() }.buttonStyle(.bordered)
        }
    }

    /// 0 finding it, 1 reaching it, 2 checking it's yours, 3 connected
    private var stage: Int {
        let s = link.step
        if s.hasPrefix("Connected") { return 3 }
        if s.contains("answered") || s.contains("saying hello") { return 2 }
        if s.contains("QUIC") || s.contains("iCloud") || s.contains("Reached") || s.contains("trying") { return 1 }
        return 0
    }

    private var stages: some View {
        let names = ["Find \(shownName)", "Reach it", "Check this iPhone is allowed", "Connected"]
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(names.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    Image(systemName: i < stage ? "checkmark.circle.fill" : i == stage ? "circle.dotted" : "circle")
                        .foregroundStyle(i < stage ? Color.phosphor : i == stage ? .primary : Color.quiet)
                        .symbolEffect(.pulse, isActive: i == stage)
                    Text(names[i]).font(.footnote.weight(i == stage ? .semibold : .regular))
                        .foregroundStyle(i <= stage ? .primary : Color.quiet)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(i < stage ? "done" : i == stage ? "in progress" : "waiting")
            }
        }
        .padding(12)
        .frame(maxWidth: 300, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    /// When Bonjour can't see it (another subnet, a guest network, a PC that won't announce itself): type the address the computer shows.
    private var addressEntry: some View {
        DisclosureGroup(isExpanded: $showAddress) {
            HStack {
                TextField("192.168.1.20", text: $address)
                    .keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { connectAddress() }
                Button("Connect") { connectAddress() }.buttonStyle(MainButton(wide: false)).disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("Your computer shows its address in Triage › Settings › iPhone, or Phone on a PC.").font(.caption2).foregroundStyle(Color.quiet)
        } label: {
            Label("Not listed? Type its address", systemImage: "number").font(.subheadline)
        }
        .tint(.secondary)
    }

    private func connectAddress() {
        let a = address.trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty else { return }
        UserDefaults.standard.set(a, forKey: "link.lastAddress")
        link.connect(host: a)
    }

    /// What the phone is doing, without transport names (those live under Details).
    private var plainStep: String { ConnWords.step(link.step, shownName) }

    /// The raw notes (each way tried and why it failed, the computer's own report), folded away until asked for.
    @ViewBuilder private func detailsCard(_ why: String?) -> some View {
        if why != nil || !link.notes.isEmpty || link.phase.isConnecting {
            DisclosureGroup(isExpanded: $details) {
                VStack(alignment: .leading, spacing: 4) {
                    if let why { Text(why).font(.caption.weight(.semibold)).foregroundStyle(Color.amber) }
                    if link.phase.isConnecting, !link.step.isEmpty { Text(link.step).font(.caption.monospaced()).foregroundStyle(Color.quiet) }
                    ForEach(Array(link.notes.enumerated()), id: \.offset) { _, n in Text("• " + n).font(.caption).foregroundStyle(Color.quiet) }
                    if link.notes.isEmpty && why == nil { Text("Nothing's gone wrong yet.").font(.caption).foregroundStyle(Color.quiet) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            } label: {
                Text("Details").font(.caption.weight(.bold)).foregroundStyle(Color.quiet).frame(minHeight: 44)
            }
            .tint(.secondary)
            .padding(.horizontal, 12)
            .background(Color.glass700, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

private extension MacLink.Phase {
    var isConnecting: Bool { if case .connecting = self { return true }; return false }
}

/// After pairing: will this work away from home? Straight from what the computer reported on this connection.
struct ReachVerdict: View {
    let away: Bool
    var onClose: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: away ? "checkmark.seal.fill" : "house.fill")
                .foregroundStyle(away ? Color.healthy : Color.amber)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(away ? "Works away from home" : "Only works on home Wi-Fi for now").font(.subheadline.weight(.semibold))
                Text(away ? "Your router lets your iPhone in from anywhere: cellular, a café, the office."
                          : "Fix it on your \(W.mac): \(W.phonePage). Turn on Reach from anywhere there. If it still says home only, turn on the port setting (UPnP) in your router's app.")
                    .font(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Color.quiet)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-12)
                .accessibilityLabel("Dismiss")
            }
        }
        .accessibilityElement(children: .contain)
    }
}


/// Spots the commonest cause of "it sees my computer but can't connect": the phone and the computer are on
/// different Wi-Fi networks (a guest network, a neighbour's, a second router). Compares the phone's own private
/// IPv4 network with the private addresses the computer last published.
enum OtherWiFi {
    /// The computer's network ("192.168.68.x") when none of its private addresses share the phone's network.
    static func differs(_ theirs: [String]) -> String? {
        let mine = phoneNets()
        let private4 = theirs.map { $0.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "") }
            .map { $0.split(separator: ":").count == 2 ? String($0.split(separator: ":")[0]) : $0 }
            .filter(isPrivate4)
        guard !mine.isEmpty, !private4.isEmpty else { return nil }
        if private4.contains(where: { mine.contains(net($0)) }) { return nil }
        return net(private4[0]) + ".x"
    }

    private static func net(_ ip: String) -> String { ip.split(separator: ".").prefix(3).joined(separator: ".") }

    private static func isPrivate4(_ ip: String) -> Bool {
        let o = ip.split(separator: ".").compactMap { Int($0) }
        guard o.count == 4 else { return false }
        return o[0] == 10 || (o[0] == 192 && o[1] == 168) || (o[0] == 172 && (16...31).contains(o[1]))
    }

    /// The phone's Wi-Fi networks (en0..), as their first three octets.
    private static func phoneNets() -> Set<String> {
        var out = Set<String>()
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return out }
        defer { freeifaddrs(head) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            guard let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET),
                  String(cString: ifa.ifa_name).hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let ip = String(cString: host)
                if isPrivate4(ip) { out.insert(net(ip)) }
            }
        }
        return out
    }
}
