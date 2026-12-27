/// Tech debt row 4 (12-26): the number and yes/no words that many play log lines share, in one
/// place. Fixed words and numbers only.
enum LogText {
    /// Seconds as whole milliseconds, rounded.
    static func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }

    /// The middle value, or the mean of the two middle values for an even count. nil when empty.
    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted(), mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }

    /// "yes" or "no".
    static func yesNo(_ value: Bool) -> String { value ? "yes" : "no" }

    /// "yes" or "no", or `unknown` when the value is not known.
    static func yesNo(_ value: Bool?, unknown: String) -> String { value.map { yesNo($0) } ?? unknown }
}
