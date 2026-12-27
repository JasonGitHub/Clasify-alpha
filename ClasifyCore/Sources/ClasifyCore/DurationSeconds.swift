extension Duration {
    /// Tech debt row 7 (12-26): the duration in seconds, with its fraction. One rule for the
    /// places that turn a clock's `Duration` into seconds.
    public var inSeconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
