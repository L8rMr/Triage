import SwiftUI

// MARK: - What the big pages know, for a look that arranges one its own way
//
// The page keeps doing its work (loading, asking first, undo). A look gets the facts and the things that can be done.

struct HomeModel {
    struct Action: Identifiable { let id: String; let title: String; let icon: String; var enabled = true; let go: () -> Void }
    /// Storage, memory, battery.
    struct Level: Identifiable { let id: String; let title: String; let icon: String; let value: String; let meter: Meter; let go: () -> Void }
    /// Screen time, the day's heart, uptime, the computer, the hungriest apps.
    struct Tile: Identifiable { let id: String; let title: String; let content: AnyView; let go: () -> Void }
    let computer: String
    let greeting: String
    let sentence: String
    let connected: Bool
    let pulse: PulseReading
    let line: (_ height: CGFloat) -> AnyView
    let openHeart: () -> Void
    let needs: [Need]
    let actions: [Action]
    let levels: [Level]
    let tiles: [Tile]
    /// Other connected computers, how old the reading is, and what to know after pairing. Empty most days.
    let news: AnyView
    let vitals: Vitals?
    let glance: Glance?
    let width: CGFloat
}

struct HeartModel {
    struct Line: Identifiable { let id: String; let title: String; let value: String; let who: String; let meter: Meter; let go: () -> Void }
    let computer: String
    let sentence: String
    let pulse: PulseReading
    let line: (_ height: CGFloat) -> AnyView
    let lines: [Line]
    let health: Int?
    let uptime: Double?
    /// The last readings, oldest first.
    let history: [Double]
    let awake: Binding<Bool>
    let canAwake: Bool
    let openHistory: () -> Void
    let openHeat: () -> Void
    let vitals: Vitals?
    let width: CGFloat
}

struct SpaceModel {
    struct Group: Identifiable {
        let id: String, title: String, detail: String
        let size: Double
        let safe: Bool
        let state: CheckState
        let parts: [SpaceTarget.Part]
        /// How many smaller things aren't listed.
        let hidden: Int
        let toggle: () -> Void
    }
    let computer: String
    let loading: Bool
    let groups: [Group]
    let isPicked: (_ path: String) -> Bool
    let toggle: (_ path: String) -> Void
    let picked: Double
    let total: Double
    let trash: Double
    let canEdit: Bool
    /// Asks first, then moves what's ticked to the Trash.
    let clear: () -> Void
    /// Asks first. It can't be undone.
    let empty: () -> Void
}

struct AppsModel {
    let computer: String
    /// Biggest first by whichever is picked.
    let apps: [AppInfo]
    let byMemory: Binding<Bool>
    let worst: AppInfo?
    let canEdit: Bool
    /// Both ask first.
    let quit: (AppInfo) -> Void
    let force: (AppInfo) -> Void
}

struct ToolsModel {
    struct Item: Identifiable { let id: String; let title: String; let brief: String; let what: String; let icon: String; let on: Bool; let enabled: Bool; let pinned: Bool; let go: () -> Void; let pin: () -> Void }
    let computer: String
    let pulse: PulseReading
    let query: Binding<String>
    let pinned: [Item]
    struct Shelf: Identifiable { let name: String; let items: [Item]; var id: String { name } }
    let groups: [Shelf]
    /// What the search found; nil while nobody's searching.
    let found: [Item]?
    let editPins: () -> Void
    /// Something to know under the list (this phone can only look). Always place it.
    var note: String? = nil
}
