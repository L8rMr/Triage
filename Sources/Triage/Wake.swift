import Foundation
import Network

/// Wake-on-LAN: this computer's network card address for phones to keep (so they can wake it when it sleeps), and
/// sending the "magic packet" for a phone that asks this computer to wake another one on the same network.
enum Wake {
    /// en0 (Wi-Fi, or Ethernet on a desktop Mac) and any other active Ethernet: hardware address and broadcast address.
    static func mine() -> [[String: Any]] {
        var macs: [String: String] = [:], bcasts: [String: String] = [:]
        var p: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&p) == 0, let first = p else { return [] }
        defer { freeifaddrs(p) }
        for q in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = q.pointee
            let name = String(cString: i.ifa_name)
            guard name.hasPrefix("en"), (i.ifa_flags & UInt32(IFF_UP)) != 0, let a = i.ifa_addr else { continue }
            if a.pointee.sa_family == UInt8(AF_LINK) {
                a.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { dl in
                    let d = dl.pointee
                    guard d.sdl_alen == 6 else { return }
                    var bytes = [UInt8](repeating: 0, count: 6)
                    withUnsafePointer(to: dl.pointee.sdl_data) { ptr in
                        ptr.withMemoryRebound(to: UInt8.self, capacity: Int(d.sdl_nlen) + 6) { b in
                            for k in 0..<6 { bytes[k] = b[Int(d.sdl_nlen) + k] }
                        }
                    }
                    macs[name] = bytes.map { String(format: "%02x", $0) }.joined(separator: ":")
                }
            } else if a.pointee.sa_family == UInt8(AF_INET), let b = i.ifa_dstaddr, (i.ifa_flags & UInt32(IFF_BROADCAST)) != 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(b, socklen_t(b.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 { bcasts[name] = String(cString: host) }
            }
        }
        return macs.keys.sorted().compactMap { n in
            guard let b = bcasts[n], let m = macs[n] else { return nil }
            return ["mac": m, "bcast": b, "wired": n != "en0"]
        }
    }

    /// The magic packet: six 0xFF, then the address sixteen times, to the network broadcast and 255.255.255.255.
    @discardableResult
    static func send(mac: String, bcast: String?) -> Bool {
        let hex = mac.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
        guard hex.count == 12, let _ = UInt64(hex, radix: 16) else { return false }
        var m = [UInt8](); var i = hex.startIndex
        while i < hex.endIndex { let j = hex.index(i, offsetBy: 2); m.append(UInt8(hex[i..<j], radix: 16)!); i = j }
        let pkt = [UInt8](repeating: 0xFF, count: 6) + Array([[UInt8]](repeating: m, count: 16).joined())
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        var sent = false
        for target in [bcast, "255.255.255.255"].compactMap({ $0 }) {
            for port: UInt16 in [9, 7] {
                var sa = sockaddr_in(); sa.sin_family = sa_family_t(AF_INET); sa.sin_port = port.bigEndian
                inet_pton(AF_INET, target, &sa.sin_addr)
                for _ in 0..<3 {
                    let n = withUnsafePointer(to: &sa) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, pkt, pkt.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
                    if n == pkt.count { sent = true }
                }
            }
        }
        return sent
    }
}
