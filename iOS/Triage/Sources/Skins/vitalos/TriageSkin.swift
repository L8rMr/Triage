import SwiftUI

/// Triage, the default look: one sentence, one pulse, then readings. /tmp/era/triage/SPEC.md is what it's built from.
///
/// Most of the shared drawing was made for this look, so what's here is only what's its own: the floating tab bar, the
/// page that fades out under it, and a pulse you can feel.
final class TriageSkin: Skin {
    let id = "vitalos"

    let extras = [Extra(id: "feel", title: "Feel the Pulse", what: "Rest a thumb on the pulse, on any page, to feel each beat. A tap still opens Heart.")]

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (32, .semibold)
        case .title: return (28, .semibold)
        case .title2: return (20, .semibold)
        case .title3: return (20, .semibold)
        case .headline: return (17, .semibold)
        case .body, .callout: return (16, .regular)
        case .subheadline: return (15, .regular)
        case .footnote, .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }

    // MARK: The shell

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full {
                    sidebar(s.sidebar).frame(width: 248)
                    Rectangle().fill(t.line).frame(width: 1).ignoresSafeArea()
                }
                s.page(0).frame(maxWidth: .infinity)
            })
        }
        return AnyView(GeometryReader { g in
            // 22 up from the glass, or a little less on a phone with a Home button
            let safe = g.safeAreaInsets.bottom, lift: CGFloat = safe > 0 ? 22 : 12, shown = !s.typing && !s.full
            ZStack(alignment: .bottom) {
                s.page(shown ? 64 + lift - safe + 6 : 0)
                if shown {
                    self.tabBar(s.tabs).padding(.horizontal, 16).padding(.bottom, lift).padding(.top, 40)
                        .background {
                            VStack(spacing: 0) {
                                LinearGradient(colors: [self.t.bg.opacity(0), self.t.bg], startPoint: .top, endPoint: .bottom).frame(height: 44)
                                self.t.bg
                            }
                            .allowsHitTesting(false)
                        }
                        .ignoresSafeArea(.container, edges: .bottom)
                }
            }
        })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 3) {
                        TabIcon(i, side: 25).foregroundStyle(i.on ? self.t.accent : self.t.dim)
                        Text(i.title).font(.system(size: 12, weight: i.on ? .semibold : .medium)).foregroundStyle(i.on ? self.t.ink : self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(i.on ? self.t.selection : .clear, in: Capsule())
                }
            }
        }
        .padding(4)
        .background { Capsule().fill(self.t.surface).shadow(color: .black.opacity(0.14), radius: 12, y: 8) }
        .overlay(Capsule().strokeBorder(self.t.line, lineWidth: 1)))
    }
}
