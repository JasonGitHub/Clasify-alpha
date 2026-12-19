/// The store build (Jason 23:57 JST 12-19: "a build ready for release without the lab"): one gate
/// for every hidden Click lab switch. The phone app sets it from `#if PHONE_STORE` (the Mac App
/// Store app's `STORE` is another flag) through `Store(labs:)` and `AppState.labsAllowed`. With
/// the gate off, a stored switch has no effect; with it on, each acts exactly as before. Remove
/// with the lab before 1.0.
/// - `clicklab.on` and the 7 Center presses on About: `Features.clickLab`.
/// - `flowclock60.on` (strip on the clock at 60 Hz) and `moveclock.off` (screen moves off the
///   clock): `clock60(stored:)` and `movesOff(stored:)` here.
/// - The click player choice and the `-ClickCalibration` argument live only in the lab sheet,
///   which the store build does not compile.
public struct LabSwitches: Equatable, Sendable {
    /// UserDefaults keys of the two phone switches (the app reads them).
    public static let clock60Key = "flowclock60.on", movesOffKey = "moveclock.off"
    /// The gate: true in test builds, false in the store build.
    public let allowed: Bool

    public init(allowed: Bool) { self.allowed = allowed }

    /// `flowclock60.on` as stored, through the gate.
    public func clock60(stored: Bool) -> Bool { allowed && stored }

    /// `moveclock.off` as stored, through the gate.
    public func movesOff(stored: Bool) -> Bool { allowed && stored }
}
