/// The iPhone's body builds (CLA-408, Jason "lets build it" 23:23 JST 12-26, Designer 2's
/// body-build-spec.md): the device's shell, center button, wheel, marks and screen border as one
/// set of parts (`BuildParts` in the skins). Nothing on the screen changes. Invisible is today's
/// device with the Black wheel. Not the Mac's `DeviceBody`.
public enum BodyBuild: String, CaseIterable, Sendable {
    case invisible = "Invisible", invisibleRed = "Invisible Red", graphite = "Graphite"
    case silver = "Silver", silverBlack = "Silver Black"
}

extension AppState {
    /// The build that the device draws: Invisible while `Features.bodyBuild` is off, and on the Mac.
    public var shownBuild: BodyBuild { features.bodyBuild ? bodyBuild : .invisible }
}
