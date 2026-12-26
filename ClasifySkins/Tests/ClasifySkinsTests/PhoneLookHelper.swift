import ClasifyCore

extension AppState {
    /// The iPhone's look in a test: White is Dark Mode Off, Dark is On. Dark also ends the setup,
    /// because the first run stays White.
    var phoneLook: ScreenGlass {
        get { cardLook }
        set {
            darkMode = newValue == .dark ? .on : .off
            if newValue == .dark { setupDone = true }
        }
    }
}
