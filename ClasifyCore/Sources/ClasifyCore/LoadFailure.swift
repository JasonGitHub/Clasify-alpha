/// CLA-323: what a failed Apple Music load left playing. A load sets its new queue only after
/// its song read worked. A read that fails first leaves the old queue playing; a prepare or a
/// play that fails after the new queue was set leaves nothing playing (the old queue is gone).
public enum LoadFailure {
    /// True when load `failed` had set the player's queue (`queueSetBy` is the load that set
    /// the queue now in the player, nil when none did), so the old song no longer plays.
    public static func oldSongStopped(queueSetBy: Int?, failed: Int) -> Bool {
        false  // CLA-323 red stub
    }
}
