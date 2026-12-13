import Foundation

/// CLA-230: what the Store writes to the iPhone's play log (`playLog`). Off on the Mac.
extension Store {
    /// One line for each effect sent to the player, for the engine's reports, for a load that
    /// failed, for a new toast and for a change of the play settings.
    func logPlay(_ action: Action, from before: AppState, effects: [Effect]) {
        let log = playLog
        guard log.isOn else { return }
        switch action {
        case .trackChanged(let id, let playing, let gen): log.add("engine track \(id) playing \(playing) gen \(gen)")
        case .trackEnded(let gen): log.add("engine ended gen \(gen)")
        case .loadFailed(let message, let gen): log.add("load failed gen \(gen): \(message)")
        case .playbackFailed(let message, let gen): log.add("play failed gen \(gen): \(message)")
        case .readFailed(let token, let status): log.add("read failed token \(token) status \(status.map(String.init) ?? "-")")
        default: break
        }
        for effect in effects {
            switch effect {
            case .load(let id, let context, let autoplay, let gen):
                // The row picked on the screen before the action: a select opens Now Playing first.
                log.add("send load track \(id) list \(context ?? "-") row \(before.top.sel) on \(before.top.screen) autoplay \(autoplay) gen \(gen)")
            case .pause: log.add("send pause")
            case .resume: log.add("send play")
            case .stop: log.add("send stop")
            case .next(let gen): log.add("send next gen \(gen)")
            case .prev(let gen): log.add("send prev gen \(gen)")
            // A scrub seeks on each wheel step: the player logs the scrub's start and end (CLA-236).
            case .setShuffle(let on): log.add("send shuffle \(on)")
            case .setRepeat(let mode): log.add("send repeat \(mode.rawValue)")
            default: break
            }
        }
        if !state.toast.isEmpty && state.toast != before.toast { log.add("toast \(state.toast)") }
        if state.settings.playValues != before.settings.playValues { log.add(state.settings.playValues) }
    }
}

extension Settings {
    /// CLA-230: the settings that change what plays, as one log line.
    public var playValues: String {
        "settings library \(songsScope.rawValue), cover flow \(coverFlowShows.rawValue), "
            + "shuffle \(shuffle), repeat \(repeatMode.rawValue)"
    }
}
