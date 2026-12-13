/// CLA-272 (Jason "ok" 23:44 JST 12-13): the audio quality mark under the song's words on the
/// iPhone's Now Playing. Only these four show; any other quality (for example lossy stereo)
/// shows no mark.
public enum AudioBadge: String, CaseIterable, Sendable {
    case lossless = "Lossless", hiResLossless = "Hi-Res Lossless", dolbyAtmos = "Dolby Atmos", dolbyAudio = "Dolby Audio"
}

/// CLA-272: the quality that the engine reported for one song, by its ID. Memory only.
public struct AudioBadgeReport: Equatable, Sendable {
    public var badge: AudioBadge?, track: String
    public init(_ badge: AudioBadge?, track: String) { self.badge = badge; self.track = track }
}

extension AppState {
    /// CLA-272: the mark Now Playing shows: the last report for the current song, while the
    /// Audio Quality setting shows it. A pause keeps it; another song has none until its report.
    public var audioBadge: AudioBadge? {
        guard features.audioBadge, audioQuality, let report = audioReport, report.track == current?.track else { return nil }
        return report.badge
    }
}
