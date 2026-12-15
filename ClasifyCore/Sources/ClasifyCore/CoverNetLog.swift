/// CLA-321 study 2 (log only): the network times of our own cover loads from Apple's image
/// server, so the play log shows how fast the phone reaches Apple on this network. MusicKit
/// hides the times of its own reads; covers are the only requests of ours we can time.
/// Times and counts only: no host, no URL, no address.
public struct CoverNetSample: Sendable, Equatable {
    /// Milliseconds; nil when the step did not run (a reused connection has no DNS, connect or TLS).
    public var dns: Int?, connect: Int?, tls: Int?
    /// From the request's start to the first response byte.
    public var firstByte: Int?
    public var reused: Bool
    /// True for an IPv6 remote address, nil when not known.
    public var ipv6: Bool?
    /// "h2", "h3", "http/1.1", or nil.
    public var protocolName: String?

    public init(dns: Int?, connect: Int?, tls: Int?, firstByte: Int?, reused: Bool, ipv6: Bool?, protocolName: String?) {
        self.dns = dns; self.connect = connect; self.tls = tls; self.firstByte = firstByte
        self.reused = reused; self.ipv6 = ipv6; self.protocolName = protocolName
    }
}

/// The samples since the last line, and when that line was written: at most one line a minute.
public struct CoverNetLog: Sendable {
    public static let gap: Double = 60
    private var samples: [CoverNetSample] = []
    private var lastLine: Double?

    public init() {}

    /// Adds a sample at `now` (seconds). Returns the line when a minute has passed since the
    /// last one (or for the first sample), and starts over.
    public mutating func add(_ sample: CoverNetSample, now: Double) -> String? {
        samples.append(sample)
        if let lastLine, now - lastLine < Self.gap { return nil }
        lastLine = now
        defer { samples = [] }
        return Self.line(samples)
    }

    static func line(_ samples: [CoverNetSample]) -> String {
        func median(_ values: [Int?]) -> String {
            let sorted = values.compactMap { $0 }.sorted()
            return sorted.isEmpty ? "-" : "\(sorted[sorted.count / 2]) ms"
        }
        let new = samples.filter { !$0.reused }
        let protocols = Dictionary(grouping: samples.compactMap(\.protocolName), by: { $0 })
            .map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", ")
        return "cover net: \(samples.count) loads, \(samples.count - new.count) on a reused connection, "
            + "median dns \(median(new.map(\.dns))), connect \(median(new.map(\.connect))), tls \(median(new.map(\.tls))), "
            + "first byte \(median(samples.map(\.firstByte))), ipv6 \(samples.filter { $0.ipv6 == true }.count) of \(samples.count), "
            + "protocols \(protocols.isEmpty ? "-" : protocols)"
    }
}
