import SwiftUI

/// Every computer the phone is connected to, each with its live pulse. Tap one to put it on screen; the others keep
/// beating here. Only shows when there's more than one.
struct ComputerStrip: View {
    @ObservedObject private var links = Links.shared
    var compact = false
    /// Takes the room it's given even when hidden (it stands in for a spacer in a toolbar).
    var fill = false
    /// Little room: the computers that aren't on screen are just an icon and a pulse.
    var tight = false

    var body: some View {
        if links.live.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(links.live, id: \.macName) { l in Chip(link: l, on: l === links.active, compact: compact, tight: tight) }
                }
                .padding(.horizontal, tight ? 0 : 12)
            }
            .padding(.vertical, compact ? 0 : 6)
            .background(compact ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.bar))
        } else if fill {
            Color.clear.frame(height: 1)
        }
    }

    private struct Chip: View {
        @ObservedObject var link: MacLink
        let on: Bool
        let compact: Bool
        let tight: Bool

        var body: some View {
            Button { withAnimation(.snappy) { Links.shared.select(link) } } label: {
                HStack(spacing: 6) {
                    Image(systemName: link.isPC ? "pc" : "laptopcomputer").font(.caption)
                    if on || !tight { Text(link.macName).font(.footnote.weight(on ? .semibold : .regular)).lineLimit(1).truncationMode(.middle).frame(maxWidth: tight ? 170 : nil) }
                    pulse
                }
                .padding(.horizontal, 10).padding(.vertical, tight ? 9 : compact ? 5 : 7)
                .background(on ? Color.phosphor.opacity(0.22) : Color.primary.opacity(0.07), in: Capsule())
                .overlay(Capsule().stroke(on ? Color.phosphor.opacity(0.7) : .clear, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .contextMenu {
                if !on { Button { Links.shared.select(link) } label: { Label("Show", systemImage: "eye") } }
                Button(role: .destructive) { Links.shared.close(link) } label: { Label("Disconnect", systemImage: "xmark") }
            }
            .accessibilityLabel("\(link.macName), \(link.vitals.map { "\(Int($0.bpm)) beats per minute" } ?? "connecting")\(on ? ", on screen" : "")")
        }

        @ViewBuilder private var pulse: some View {
            if link.phase == .ready, !link.reconnecting, let v = link.vitals {
                Text("\(Int(v.bpm))").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Color.pulse(v.bpm))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: Int(v.bpm))
            } else if case .failed = link.phase {
                Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
    }
}

/// On the connect screen while other computers are still connected: one tap back to them.
struct BackToLive: View {
    @ObservedObject private var links = Links.shared
    @EnvironmentObject var link: MacLink

    var body: some View {
        let others = links.live.filter { $0 !== link && $0.phase == .ready }
        if !others.isEmpty {
            VStack(spacing: 8) {
                ForEach(others, id: \.macName) { l in
                    Button { withAnimation(.snappy) { links.back(to: l) } } label: {
                        Label("Back to \(l.macName)", systemImage: l.isPC ? "pc" : "laptopcomputer")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}
