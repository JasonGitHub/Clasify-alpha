/// CLA-414: how old the input is that the store takes now, in seconds. The iPhone's wheel sends its
/// inputs just after the touch event that made them, sometimes a frame later. The rules that measure
/// the time between two steps (`WheelSpeed`, the letters) read the time the finger made them, so a
/// step that waited does not make the list run faster.
@MainActor public enum InputAge {
    public private(set) static var seconds = 0.0

    /// Runs `send`, which gives the store an input made `age` seconds ago.
    public static func with(_ age: Double, _ send: () -> Void) {
        let before = seconds
        seconds = max(age, 0)
        defer { seconds = before }
        send()
    }
}
