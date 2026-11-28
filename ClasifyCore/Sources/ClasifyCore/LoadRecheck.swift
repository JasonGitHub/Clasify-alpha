/// CLA-204: after Spotify took a play command, the Spotify player handles its newest cluster
/// state again: at once, and when the 3 s load window ends. States come only on changes, so a
/// song that plays on sends none. A state that came while the load was not ours yet, or one
/// that the window dropped (for example a relinked track URI), would else leave the Now
/// Playing bar at 0:00 for the whole song. In the core, so the rule has tests on Linux.
public enum LoadRecheck {
    public enum Moment: Sendable { case ack, windowEnd }

    /// - Parameters:
    ///   - onOurDevice: the state shows this Mac as the active device. A state with another
    ///     device or none never ends our control here; the next real change still does.
    ///   - cameAfterPlay: the state came after the play command went out. An older one shows
    ///     the song from before the load.
    ///   - taken: `handle` already passed that state through the load window.
    ///   - commandsAfterPlay: a pause, skip or seek went out after the play command. The
    ///     newest state can be from before it, so only the window end handles it.
    public static func handles(
        at moment: Moment, onOurDevice: Bool, cameAfterPlay: Bool, taken: Bool, commandsAfterPlay: Bool
    ) -> Bool {
        guard onOurDevice, cameAfterPlay, !taken else { return false }
        return moment == .windowEnd || !commandsAfterPlay
    }
}
