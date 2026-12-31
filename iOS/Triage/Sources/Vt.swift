import Foundation

// The terminal's brain: bytes from a shell go in, a grid of letters and colors comes out. No drawing, no network.
// The same code as Vt.kt on Android, and both are checked against the same recordings (vt-vectors.json), whose right
// answers came from xterm.js.

struct VtRow {
    static let blank: Int32 = 32, tail: Int32 = -1, marked: Int32 = 0x200000, rgb: Int32 = 0x1000000
    static let bold: UInt8 = 1, dim: UInt8 = 2, italic: UInt8 = 4, line: UInt8 = 8, inverse: UInt8 = 16, hidden: UInt8 = 32, strike: UInt8 = 64

    struct Cell: Equatable {
        var ch = VtRow.blank          // a letter; marked + n for one with accents (Vt.marks); tail for a wide letter's second half
        var fg: Int32 = -1            // -1 the page's own; 0...255 the palette; rgb | 0xRRGGBB
        var bg: Int32 = -1
        var fl: UInt8 = 0
    }
    var cells: [Cell]
    /// This row runs on into the next: one long line, wrapped.
    var wraps = false
    /// Its last cell is empty only because a wide letter didn't fit there.
    var pads = false

    init(_ cols: Int, bg: Int32 = -1) { cells = Array(repeating: Cell(bg: bg), count: cols) }
    mutating func fit(_ cols: Int) {
        if cells.count > cols { cells.removeLast(cells.count - cols) } else if cells.count < cols { cells += Array(repeating: Cell(), count: cols - cells.count) }
    }
    /// Where the writing ends.
    var end: Int { var n = cells.count; while n > 0, cells[n - 1].ch == Self.blank, cells[n - 1].bg == -1 { n -= 1 }; return n }
}

final class Vt {
    private(set) var cols: Int, rows: Int
    private let keep: Int
    /// What scrolled off the top, oldest first.
    private(set) var past: [VtRow] = []
    private(set) var screen: [VtRow]
    private(set) var x = 0, y = 0, cursorShown = true, title = "", bells = 0
    /// What the shell asked to be told (where the cursor is, what kind of terminal this is). Send it, then clear it.
    var replies = ""
    private(set) var marks: [String] = []

    private(set) var appCursor = false        // arrows as ESC O A
    private(set) var bracketed = false        // pasted text comes in brackets
    private(set) var alt = false              // a full-screen app (vim, less) has the screen
    private(set) var mouse = 0                // 0 none, 1000 clicks, 1002 drags, 1003 everything
    private(set) var mouseSgr = false
    private var origin = false, wrap = true, insert = false, newline = false

    private var fg: Int32 = -1, bg: Int32 = -1, fl: UInt8 = 0
    private var pending = false               // the last column is full: the next letter starts a new row
    private var top = 0, bottom: Int
    private var tabs: [Bool]
    private var sets = [false, false]         // line drawing
    private var shift = 0
    private var last: UInt32 = 0

    private struct Saved { var x: Int, y: Int, fg: Int32, bg: Int32, fl: UInt8, sets: [Bool], shift: Int, origin: Bool, pending: Bool }
    private var saved: Saved?, savedMain: Saved?
    private var main: [VtRow]?, mainTop = 0, mainBottom = 0

    init(cols: Int, rows: Int, keep: Int = 3000) {
        self.cols = max(2, cols); self.rows = max(1, rows); self.keep = keep
        screen = Array(repeating: VtRow(self.cols), count: self.rows); bottom = self.rows - 1
        tabs = (0..<self.cols).map { $0 % 8 == 0 }
    }

    // MARK: Bytes in

    private enum S { case ground, esc, escMid, csi, csiSkip, osc, string }
    private var s = S.ground
    private var esc = false                   // inside OSC or a string: the last byte was ESC
    private var nums = [Int](repeating: 0, count: 32), sub = [Bool](repeating: false, count: 32)      // sub: this number followed a colon
    private var n = 0, seen = false, mark: UInt8 = 0, mid: UInt8 = 0
    private var oscBytes: [UInt8] = []
    private var need = 0, code: UInt32 = 0, least: UInt32 = 0

    func feed(_ d: Data) { d.withUnsafeBytes { for b in $0 { byte(b) } } }

    private func byte(_ c: UInt8) {
        switch s {
        case .osc: osc(c); return
        case .string:
            if c == 0x18 || c == 0x1a { s = .ground } else if esc { s = .ground; esc = false; if c != 0x5c { s = .esc; escape(c) } } else if c == 0x1b { esc = true }
            return
        case .ground:
            if need > 0 {
                if c & 0xc0 == 0x80 {
                    code = code << 6 | UInt32(c & 0x3f); need -= 1
                    if need == 0 { put(code < least || code > 0x10ffff || (0xd800...0xdfff).contains(code) ? 0xfffd : code) }
                    return
                }
                need = 0; put(0xfffd)
            }
            switch c {
            case 0..<0x20: control(c)
            case 0x20..<0x7f: put(UInt32(c))
            case 0x7f: break
            case 0xc2...0xdf: need = 1; code = UInt32(c & 0x1f); least = 0x80
            case 0xe0...0xef: need = 2; code = UInt32(c & 0x0f); least = 0x800
            case 0xf0...0xf4: need = 3; code = UInt32(c & 0x07); least = 0x10000
            default: put(0xfffd)
            }
            return
        default: break
        }
        if c == 0x18 || c == 0x1a { s = .ground; return }
        if c == 0x1b { begin(); return }
        if c < 0x20 { control(c); return }
        if c == 0x7f { return }
        switch s {
        case .esc: escape(c)
        case .escMid: if c < 0x30 { mid = c } else { s = .ground; escaped(c) }
        case .csi: csi(c)
        case .csiSkip: if c >= 0x40 { s = .ground }
        default: break
        }
    }

    private func begin() { s = .esc; mid = 0; mark = 0; n = 0; seen = false; for i in 0..<32 { nums[i] = 0; sub[i] = false } }

    private func control(_ c: UInt8) {
        if c != 27 { last = 0 }
        switch c {
        case 7: bells += 1
        case 8: if x > 0 { x -= 1 }; pending = false
        case 9: tab(1)
        case 10, 11, 12: down(); if newline { x = 0 }
        case 13: x = 0; pending = false
        case 14: shift = 1
        case 15: shift = 0
        case 27: begin()
        default: break
        }
    }

    private func escape(_ c: UInt8) {
        s = .ground; if c != UInt8(ascii: "[") { last = 0 }
        switch Character(UnicodeScalar(c)) {
        case "[": s = .csi
        case "]": s = .osc; oscBytes = []; esc = false
        case "P", "X", "^", "_": s = .string; esc = false
        case "7": save()
        case "8": restore()
        case "D": down()
        case "E": x = 0; down()
        case "M": up()
        case "H": if x < cols { tabs[x] = true }
        case "c": reset()
        default: if (0x20...0x2f).contains(c) { mid = c; s = .escMid }
        }
    }

    private func escaped(_ c: UInt8) {
        switch Character(UnicodeScalar(mid)) {
        case "(": sets[0] = c == UInt8(ascii: "0")
        case ")": sets[1] = c == UInt8(ascii: "0")
        case "#" where c == UInt8(ascii: "8"):
            for i in 0..<rows { screen[i] = VtRow(cols); for q in 0..<cols { screen[i].cells[q].ch = 69 } }
            x = 0; y = 0; pending = false
        default: break
        }
    }

    private func osc(_ c: UInt8) {
        if c == 7 || (esc && c == 0x5c) { s = .ground; esc = false; told(); return }
        if c == 0x18 || c == 0x1a { s = .ground; esc = false; return }
        if esc { esc = false; told(); begin(); escape(c); return }
        if c == 0x1b { esc = true; return }
        if oscBytes.count < 2048 { oscBytes.append(c) }
    }

    /// Only the name of the window. The clipboard (52) stays out of a program's reach, on purpose.
    private func told() {
        let t = String(decoding: oscBytes, as: UTF8.self)
        guard let i = t.firstIndex(of: ";"), t[..<i] == "0" || t[..<i] == "2" else { return }
        title = String(String.UnicodeScalarView(t[t.index(after: i)...].unicodeScalars.filter { $0.value >= 32 }.prefix(200)))
    }

    private func csi(_ c: UInt8) {
        switch c {
        case 0x30...0x39: seen = true; if n < 32 { nums[n] = min(99999, nums[n] * 10 + Int(c) - 0x30) }
        case 0x3a, 0x3b: seen = true; if n < 31 { n += 1; nums[n] = 0; sub[n] = c == 0x3a } else { s = .csiSkip }
        case 0x3c...0x3f: if !seen && n == 0 && mark == 0 { mark = c } else { s = .csiSkip }
        case 0x20...0x2f: mid = c
        default: s = .ground; if (0x40...0x7e).contains(c) { run(Character(UnicodeScalar(c))) }
        }
    }

    private func arg(_ i: Int, _ d: Int = 1) -> Int { i <= n && nums[i] > 0 ? nums[i] : d }

    private func run(_ c: Character) {
        if c != "b" { last = 0 }               // only a letter just written can be repeated
        if mark == UInt8(ascii: "?") {
            guard mid == 0 else { return }
            switch c {
            case "h": modes(true)
            case "l": modes(false)
            case "J": erase(nums[0])
            case "K": eraseLine(nums[0])
            case "n": if nums[0] == 6 { replies += "\u{1b}[?\(y + 1 - (origin ? top : 0));\(x + 1)R" }
            default: break
            }
            return
        }
        if mark == UInt8(ascii: ">") { if c == "c" && nums[0] == 0 { replies += "\u{1b}[>0;276;0c" }; return }
        if mark != 0 { return }
        if mid != 0 { if mid == UInt8(ascii: "!") && c == "p" { soft() }; return }
        switch c {
        case "@": let k = min(arg(0), cols - x); pending = false; split(y, x); shiftRight(y, x, k); clear(y, x, x + k)
        case "A": y = max(y - arg(0), y >= top ? top : 0); pending = false
        case "B", "e": y = min(y + arg(0), y <= bottom ? bottom : rows - 1); pending = false
        case "C", "a": x = min(x + arg(0), cols - 1); pending = false
        case "D": x = max(x - arg(0), 0); pending = false
        case "E": y = min(y + arg(0), y <= bottom ? bottom : rows - 1); x = 0; pending = false
        case "F": y = max(y - arg(0), y >= top ? top : 0); x = 0; pending = false
        case "G", "`": x = min(arg(0) - 1, cols - 1); pending = false
        case "H", "f": go(arg(0) - 1, arg(1) - 1)
        case "I": tab(arg(0))
        case "J": erase(nums[0])
        case "K": eraseLine(nums[0])
        case "L": if y >= top && y <= bottom { scrollDown(y, bottom, arg(0)); x = 0; pending = false }
        case "M": if y >= top && y <= bottom { scrollUp(y, bottom, arg(0), false); x = 0; pending = false }
        case "P": let k = min(arg(0), cols - x); pending = false; split(y, x); split(y, x + k); shiftLeft(y, x, k); clear(y, cols - k, cols)
        case "S": scrollUp(top, bottom, arg(0), false)
        case "T": if n == 0 { scrollDown(top, bottom, arg(0), true) }
        case "X": let to = min(x + arg(0), cols); pending = false; split(y, x); split(y, to); clear(y, x, to)
        case "Z": pending = false; for _ in 0..<min(arg(0), cols) where x > 0 { x -= 1; while x > 0 && !tabs[x] { x -= 1 } }
        case "b": if last > 0 { for _ in 0..<min(arg(0), cols * rows) { put(last, true) } }
        case "c": if nums[0] == 0 { replies += "\u{1b}[?1;2c" }
        case "d": go(arg(0) - 1, x)
        case "g": if nums[0] == 0 { if x < cols { tabs[x] = false } } else if nums[0] == 3 { for i in tabs.indices { tabs[i] = false } }
        case "h", "l": for i in 0...n { if nums[i] == 4 { insert = c == "h" } else if nums[i] == 20 { newline = c == "h" } }
        case "m": colors()
        case "n": if nums[0] == 5 { replies += "\u{1b}[0n" } else if nums[0] == 6 { replies += "\u{1b}[\(y + 1 - (origin ? top : 0));\(x + 1)R" }
        case "r": let a = arg(0) - 1, b = min(n >= 1 && nums[1] > 0 ? nums[1] : rows, rows) - 1; if b > a { top = a; bottom = b; go(0, 0) }
        case "s": save()
        case "u": restore()
        default: break
        }
    }

    private func go(_ row: Int, _ col: Int) {
        y = origin ? min(max(row + top, top), bottom) : min(max(row, 0), rows - 1)
        x = min(max(col, 0), cols - 1); pending = false
    }

    private func modes(_ on: Bool) {
        for i in 0...n {
            switch nums[i] {
            case 1: appCursor = on
            case 6: origin = on; go(0, 0)
            case 7: wrap = on
            case 25: cursorShown = on
            case 47, 1047: swap(on)
            case 1048: if on { save() } else { restore() }
            case 1049: if on { save(); swap(true) } else { swap(false); restore() }
            case 1000, 1002, 1003: mouse = on ? nums[i] : 0
            case 1006: mouseSgr = on
            case 2004: bracketed = on
            default: break
            }
        }
    }

    private func swap(_ on: Bool) {
        guard on != alt else { return }
        alt = on
        if on { main = screen; mainTop = top; mainBottom = bottom; top = 0; bottom = rows - 1; savedMain = saved; saved = nil; screen = Array(repeating: VtRow(cols, bg: bg), count: rows) }
        else { screen = main ?? screen; main = nil; top = mainTop; bottom = mainBottom; saved = savedMain; savedMain = nil }
        for i in screen.indices { screen[i].fit(cols) }
    }

    private func save() { saved = Saved(x: x, y: y, fg: fg, bg: bg, fl: fl, sets: sets, shift: shift, origin: origin, pending: pending) }
    private func restore() {
        guard let v = saved else { x = 0; y = 0; fg = -1; bg = -1; fl = 0; sets = [false, false]; shift = 0; origin = false; pending = false; return }
        x = min(v.x, cols - 1); y = min(v.y, rows - 1); fg = v.fg; bg = v.bg; fl = v.fl; sets = v.sets; shift = v.shift; origin = v.origin; pending = v.pending && x == cols - 1
    }

    private func soft() { cursorShown = true; appCursor = false; origin = false; insert = false; wrap = true; top = 0; bottom = rows - 1; fg = -1; bg = -1; fl = 0; sets = [false, false]; shift = 0; saved = nil }

    private func reset() {
        if alt { swap(false) }
        soft(); newline = false; bracketed = false; mouse = 0; mouseSgr = false; past = []; marks = []; title = ""
        screen = Array(repeating: VtRow(cols), count: rows); tabs = (0..<cols).map { $0 % 8 == 0 }; x = 0; y = 0; pending = false; last = 0
    }

    // MARK: Letters

    private func put(_ c0: UInt32, _ again: Bool = false) {
        var c = c0
        if !again, c >= 0x60, c <= 0x7e, sets[shift] { c = Self.lines[Int(c - 0x60)] }
        let w = c < 0x300 ? 1 : Self.width(c)
        if w == 0 { if !again { accent(c) }; return }
        last = c
        if pending && wrap { screen[y].wraps = true; x = 0; pending = false; down(true) }
        let cell = VtRow.Cell(ch: Int32(c), fg: fg, bg: bg, fl: fl)
        if w == 2 && x == cols - 1 {
            if !wrap { return }
            screen[y].wraps = true; screen[y].pads = true; split(y, x); var e = cell; e.ch = VtRow.blank; screen[y].cells[x] = e; x = 0; down(true)
        }
        if insert { split(y, x); shiftRight(y, x, w) } else { split(y, x); split(y, x + w) }
        if x + w >= cols { screen[y].pads = false }
        screen[y].cells[x] = cell
        if w == 2 { var t = cell; t.ch = VtRow.tail; screen[y].cells[x + 1] = t }
        if insert, screen[y].cells[cols - 1].ch != VtRow.tail, Self.width(plain(screen[y].cells[cols - 1].ch)) == 2 { screen[y].cells[cols - 1].ch = VtRow.blank }
        x += w
        if x >= cols { x = cols - 1; pending = true } else { pending = false }
    }

    private func plain(_ c: Int32) -> UInt32 { c >= VtRow.marked ? marks[Int(c - VtRow.marked)].unicodeScalars.first!.value : c < 0 ? 32 : UInt32(c) }

    private func accent(_ c: UInt32) {
        var i = pending ? x : x - 1
        guard i >= 0, let u = UnicodeScalar(c) else { return }
        if screen[y].cells[i].ch == VtRow.tail && i > 0 { i -= 1 }
        let had = screen[y].cells[i].ch
        guard had != VtRow.tail else { return }
        var t = text(had)
        guard t.utf16.count <= 24, marks.count <= 20_000 else { return }
        t.unicodeScalars.append(u); marks.append(t); screen[y].cells[i].ch = VtRow.marked + Int32(marks.count - 1)
    }

    func text(_ c: Int32) -> String {
        if c == VtRow.tail { return "" }
        if c >= VtRow.marked { let i = Int(c - VtRow.marked); return i < marks.count ? marks[i] : " " }
        return UnicodeScalar(UInt32(c)).map { String(Character($0)) } ?? " "
    }

    /// Half of a wide letter can't stay behind when its other half goes. `at` is the first cell that changes.
    private func split(_ r: Int, _ at: Int) { if at >= 1, at < cols, screen[r].cells[at].ch == VtRow.tail { screen[r].cells[at].ch = VtRow.blank; screen[r].cells[at - 1].ch = VtRow.blank } }
    private func clear(_ r: Int, _ from: Int, _ to: Int) { for i in from..<max(from, to) { screen[r].cells[i] = VtRow.Cell(bg: bg) } }

    private func shiftRight(_ r: Int, _ at: Int, _ by: Int) { var i = cols - 1; while i >= at + by { screen[r].cells[i] = screen[r].cells[i - by]; i -= 1 } }
    private func shiftLeft(_ r: Int, _ at: Int, _ by: Int) { var i = at; while i + by < cols { screen[r].cells[i] = screen[r].cells[i + by]; i += 1 } }

    private func tab(_ k: Int) { if pending { return }; for _ in 0..<min(k, cols) where x < cols - 1 { x += 1; while x < cols - 1 && !tabs[x] { x += 1 } } }

    private func down(_ soft: Bool = false) {
        if !soft { screen[y].wraps = false; pending = false }
        if y == bottom { scrollUp(top, bottom, 1, top == 0 && !alt) } else if y < rows - 1 { y += 1 }
    }
    private func up() { pending = false; if y == top { scrollDown(top, bottom, 1) } else if y > 0 { y -= 1 } }

    private func scrollUp(_ a: Int, _ b: Int, _ k0: Int, _ keepIt: Bool) {
        let k = min(k0, b - a + 1)
        if keepIt { past.append(contentsOf: screen[a..<(a + k)]); if past.count > keep + 200 { past.removeFirst(past.count - keep) } }      // in batches: taking one off the front moves them all
        screen.removeSubrange(a..<(a + k)); screen.insert(contentsOf: Array(repeating: VtRow(cols, bg: bg), count: k), at: b - k + 1)
        if !keepIt && a > 0 { screen[a - 1].wraps = false }
    }
    private func scrollDown(_ a: Int, _ b: Int, _ k0: Int, _ plain: Bool = false) {
        let k = min(k0, b - a + 1)
        screen.removeSubrange((b - k + 1)...b); screen.insert(contentsOf: Array(repeating: VtRow(cols, bg: plain ? -1 : bg), count: k), at: a)
        screen[b].wraps = false; if a > 0 { screen[a - 1].wraps = false }
    }

    private func erase(_ how: Int) {
        let e = VtRow(cols, bg: bg)
        switch how {
        case 0: eraseLine(0); for i in (y + 1)..<max(y + 1, rows) { screen[i] = e }
        case 1: for i in 0..<y { screen[i] = e }; eraseLine(1)
        case 2: for i in 0..<rows { screen[i] = e }; pending = false
        case 3: past = []
        default: break
        }
    }
    private func eraseLine(_ how: Int) {
        switch how {
        case 0: if pending { return }; split(y, x); clear(y, x, cols); screen[y].wraps = false      // past the last column: nothing's left to erase
        case 1: split(y, x + 1); clear(y, 0, x + 1)
        case 2: clear(y, 0, cols); screen[y].wraps = false
        default: break
        }
        pending = false
    }

    // MARK: Colors

    private func colors() {
        var i = 0
        func on(_ f: UInt8) { fl |= f }
        func off(_ f: UInt8) { fl &= ~f }
        while i <= n {
            let v = nums[i]
            switch v {
            case 0: fg = -1; bg = -1; fl = 0
            case 1: on(VtRow.bold)
            case 2: on(VtRow.dim)
            case 3: on(VtRow.italic)
            case 4: if i < n && sub[i + 1] && nums[i + 1] == 0 { off(VtRow.line) } else { on(VtRow.line) }
            case 7: on(VtRow.inverse)
            case 8: on(VtRow.hidden)
            case 9: on(VtRow.strike)
            case 21: on(VtRow.line)
            case 22: off(VtRow.bold | VtRow.dim)
            case 23: off(VtRow.italic)
            case 24: off(VtRow.line)
            case 27: off(VtRow.inverse)
            case 28: off(VtRow.hidden)
            case 29: off(VtRow.strike)
            case 30...37: fg = Int32(v - 30)
            case 39: fg = -1
            case 40...47: bg = Int32(v - 40)
            case 49: bg = -1
            case 90...97: fg = Int32(v - 90 + 8)
            case 100...107: bg = Int32(v - 100 + 8)
            case 38, 48:
                let colon = i < n && sub[i + 1]
                var end = n
                if colon { end = i + 1; while end < n && sub[end + 1] { end += 1 } }
                var used = 0, c: Int32?
                if i + 2 <= end && nums[i + 1] == 5 { c = Int32(min(255, nums[i + 2])); used = 2 }
                else if i + 1 <= end && nums[i + 1] == 2 {
                    let at = colon && end - i >= 5 ? i + 3 : i + 2       // 38:2::r:g:b has an empty place for a color space
                    if at + 2 <= end { c = VtRow.rgb | Int32(min(255, nums[at]) << 16 | min(255, nums[at + 1]) << 8 | min(255, nums[at + 2])) }
                    used = at + 2 - i
                }
                if let c { if v == 38 { fg = c } else { bg = c } }
                i = colon ? end : used > 0 ? min(i + used, n) : n
            default: break
            }
            i += 1
            while i <= n && sub[i] { i += 1 }
        }
    }

    // MARK: A new size

    /// Long lines wrap again to the new width, so turning the phone never cuts one. A full-screen app redraws itself.
    func resize(_ c: Int, _ r: Int) {
        let nc = max(2, c), nr = max(1, r)
        if nc == cols && nr == rows { return }
        if alt {
            screen = (0..<nr).map { i in if i < rows { var o = screen[i]; o.fit(nc); return o } else { return VtRow(nc) } }
            if let m = main { let f = flow(m, savedMain?.x ?? 0, savedMain?.y ?? 0, nc, nr); main = f.0; if var v = savedMain { v.x = min(v.x, nc - 1); v.y = f.2; v.pending = false; savedMain = v } }
            x = min(x, nc - 1); y = min(y, nr - 1)
        } else {
            let f = flow(screen, x + (pending ? 1 : 0), y, nc, nr)
            screen = f.0; x = min(f.1, nc - 1); y = f.2
        }
        pending = false; cols = nc; rows = nr; top = 0; bottom = nr - 1; mainTop = 0; mainBottom = nr - 1
        tabs = (0..<nc).map { $0 % 8 == 0 }
    }

    private func flow(_ from: [VtRow], _ cx: Int, _ cy: Int, _ nc: Int, _ nr: Int) -> ([VtRow], Int, Int) {
        let old = past + from, at = past.count + cy
        var lastRow = old.count - 1; while lastRow > at && old[lastRow].end == 0 { lastRow -= 1 }       // empty rows under the cursor
        var out: [VtRow] = [], px = 0, py = 0, i = 0
        while i <= lastRow {
            var j = i; while j < lastRow && old[j].wraps { j += 1 }
            // one whole line, i through j
            var r = VtRow(nc), k = 0
            for q in i...j {
                let o = old[q], e = q < j ? o.cells.count - (o.pads ? 1 : 0) : o.end
                let stop = q == at ? max(e, min(cx, o.cells.count)) : e
                var m = 0
                while m < stop {
                    let w = m + 1 < o.cells.count && o.cells[m + 1].ch == VtRow.tail ? 2 : 1
                    if k + w > nc { r.wraps = true; r.pads = k < nc; out.append(r); r = VtRow(nc); k = 0 }
                    if q == at && (m == cx || (w == 2 && m + 1 == cx)) { px = k; py = out.count }
                    for u in 0..<w { r.cells[k + u] = o.cells[m + u] }
                    k += w; m += w
                }
                if q == at && cx >= stop { if k >= nc { r.wraps = true; out.append(r); r = VtRow(nc); k = 0 }; px = k; py = out.count }
            }
            out.append(r)
            i = j + 1
        }
        if out.isEmpty { out.append(VtRow(nc)) }
        let first = min(max(0, out.count - nr), py)          // the cursor stays on the screen
        past = Array(out[0..<first].suffix(keep))
        return ((0..<nr).map { first + $0 < out.count ? out[first + $0] : VtRow(nc) }, px, min(py - first, nr - 1))
    }

    // MARK: Reading it

    /// Everything, as plain text: for Copy. Wrapped rows come back as the one line they were.
    var allText: String {
        var b = "", all = past + screen
        while let l = all.last, l.end == 0, !l.wraps, all.count > 1 { all.removeLast() }
        for (i, r) in all.enumerated() {
            for q in 0..<(r.wraps ? r.cells.count - (r.pads ? 1 : 0) : r.end) { b += text(r.cells[q].ch) }
            if !r.wraps && i < all.count - 1 { b += "\n" }
        }
        while let c = b.last, c.isWhitespace { b.removeLast() }
        return b
    }

    private static let lines: [UInt32] = "◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·".unicodeScalars.map(\.value)
    private static let wide: [UInt32] = [0x1100, 0x115f, 0x231a, 0x231b, 0x2329, 0x232a, 0x23e9, 0x23ec, 0x23f0, 0x23f0, 0x23f3, 0x23f3, 0x25fd, 0x25fe, 0x2614, 0x2615, 0x2648, 0x2653, 0x267f, 0x267f, 0x2693, 0x2693,
        0x26a1, 0x26a1, 0x26aa, 0x26ab, 0x26bd, 0x26be, 0x26c4, 0x26c5, 0x26ce, 0x26ce, 0x26d4, 0x26d4, 0x26ea, 0x26ea, 0x26f2, 0x26f3, 0x26f5, 0x26f5, 0x26fa, 0x26fa, 0x26fd, 0x26fd, 0x2705, 0x2705,
        0x270a, 0x270b, 0x2728, 0x2728, 0x274c, 0x274c, 0x274e, 0x274e, 0x2753, 0x2755, 0x2757, 0x2757, 0x2795, 0x2797, 0x27b0, 0x27b0, 0x27bf, 0x27bf, 0x2b1b, 0x2b1c, 0x2b50, 0x2b50, 0x2b55, 0x2b55,
        0x2e80, 0x303e, 0x3041, 0x33ff, 0x3400, 0x4dbf, 0x4e00, 0x9fff, 0xa000, 0xa4cf, 0xa960, 0xa97f, 0xac00, 0xd7a3, 0xf900, 0xfaff, 0xfe10, 0xfe19, 0xfe30, 0xfe6f, 0xff00, 0xff60, 0xffe0, 0xffe6,
        0x16fe0, 0x18aff, 0x1b000, 0x1b2ff, 0x1f004, 0x1f004, 0x1f0cf, 0x1f0cf, 0x1f18e, 0x1f18e, 0x1f191, 0x1f19a, 0x1f200, 0x1f320, 0x1f32d, 0x1f335, 0x1f337, 0x1f37c, 0x1f37e, 0x1f393, 0x1f3a0, 0x1f3ca,
        0x1f3cf, 0x1f3d3, 0x1f3e0, 0x1f3f0, 0x1f3f4, 0x1f3f4, 0x1f3f8, 0x1f43e, 0x1f440, 0x1f440, 0x1f442, 0x1f4fc, 0x1f4ff, 0x1f53d, 0x1f54b, 0x1f54e, 0x1f550, 0x1f567, 0x1f57a, 0x1f57a, 0x1f595, 0x1f596,
        0x1f5a4, 0x1f5a4, 0x1f5fb, 0x1f64f, 0x1f680, 0x1f6c5, 0x1f6cc, 0x1f6cc, 0x1f6d0, 0x1f6d2, 0x1f6d5, 0x1f6d7, 0x1f6dc, 0x1f6df, 0x1f6eb, 0x1f6ec, 0x1f6f4, 0x1f6fc, 0x1f7e0, 0x1f7eb, 0x1f7f0, 0x1f7f0,
        0x1f90c, 0x1f93a, 0x1f93c, 0x1f945, 0x1f947, 0x1f9ff, 0x1fa70, 0x1faff, 0x20000, 0x3fffd]
    private static let none: [UInt32] = [0x300, 0x36f, 0x483, 0x489, 0x591, 0x5bd, 0x5bf, 0x5bf, 0x5c1, 0x5c2, 0x5c4, 0x5c5, 0x5c7, 0x5c7, 0x610, 0x61a, 0x64b, 0x65f, 0x670, 0x670, 0x6d6, 0x6dc, 0x6df, 0x6e4, 0x6e7, 0x6e8, 0x6ea, 0x6ed,
        0x93c, 0x93c, 0x941, 0x948, 0x94d, 0x94d, 0xe31, 0xe31, 0xe34, 0xe3a, 0xe47, 0xe4e, 0x1ab0, 0x1aff, 0x1dc0, 0x1dff, 0x200b, 0x200f, 0x202a, 0x202e, 0x2060, 0x2064, 0x20d0, 0x20f0, 0x302a, 0x302d,
        0x3099, 0x309a, 0xfe00, 0xfe0f, 0xfe20, 0xfe2f, 0xfeff, 0xfeff, 0x1f3fb, 0x1f3ff, 0xe0100, 0xe01ef]
    private static func within(_ t: [UInt32], _ c: UInt32) -> Bool {
        var a = 0, b = t.count / 2 - 1
        while a <= b { let m = (a + b) / 2; if c < t[m * 2] { b = m - 1 } else if c > t[m * 2 + 1] { a = m + 1 } else { return true } }
        return false
    }
    /// How many cells a letter takes: none for an accent, two for most emoji and East Asian writing.
    static func width(_ c: UInt32) -> Int { c < 0x300 ? 1 : within(none, c) ? 0 : c >= 0x1100 && within(wide, c) ? 2 : 1 }
}
