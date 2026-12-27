/// CLA-226 (Jason 21:24 JST 12-14, log only): the iPhone's play log line for battery use per
/// screen state. It is the whole phone's level, not this app's share. No names in the line.
public enum BatteryLine {
    /// "battery 65 %, not charging, app active, brightness 0.42, low power no, playing yes, why 5 min".
    /// `level` is 0-1, nil when iOS has no reading ("battery - %"). `app` is the app's state
    /// (active, inactive, background), `brightness` the screen's 0-1 (nil with no screen: "-"),
    /// `why` what wrote the line.
    public static func line(
        level: Double?, charging: Bool, onPower: Bool, app: String, brightness: Double?,
        lowPower: Bool, playing: Bool, why: String
    ) -> String {
        let percent = level.map { String(Int(($0 * 100).rounded())) } ?? "-"
        let power = charging ? "charging" : onPower ? "full on power" : "not charging"
        let bright = brightness.map { two(min(max($0, 0), 1)) } ?? "-"
        return "battery \(percent) %, \(power), app \(app), brightness \(bright), "
            + "low power \(LogText.yesNo(lowPower)), playing \(LogText.yesNo(playing)), why \(why)"
    }

    /// The seconds between two timed lines: 5 minutes.
    public static let every: Double = 300

    /// A timed line is due when the last line is `every` seconds old or more.
    public static func due(now: Double, last: Double?) -> Bool {
        guard let last else { return false }  // before the start line, nothing is timed
        return now - last >= every
    }

    /// 0.42, 0.40, 1.00: always two digits after the point.
    private static func two(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let fraction = hundredths % 100
        return "\(hundredths / 100).\(fraction < 10 ? "0" : "")\(fraction)"
    }
}
