/// CLA-255 (Jason's "Sure" 18:08 JST 12-12): one play log line that says which audio quality
/// MusicKit reports for the song that plays, which qualities the song offers, and where the sound
/// goes. It is not proof of the stream: MusicKit gives no bitrate or sample rate. The player
/// gives plain names (MusicKit's `AudioVariant` case names, the route's port type), never a
/// device name or account data. A value that the platform does not have shows as "-".
public struct QualityLine: Equatable, Sendable {
    /// `MusicPlayer.State.audioVariant`, nil when MusicKit reports none.
    public var now: String?
    /// The song's `audioVariants`, nil when they are not loaded.
    public var offers: [String]?
    /// The first output port's type, for example "Headphones" (iPhone only).
    public var port: String?
    /// The port can play spatial audio and the user allows it (iPhone only).
    public var spatial: Bool?
    /// The first output port's channel count (iPhone only).
    public var channels: Int?

    public init(now: String?, offers: [String]?, port: String? = nil, spatial: Bool? = nil, channels: Int? = nil) {
        self.now = now
        self.offers = offers
        self.port = port
        self.spatial = spatial
        self.channels = channels
    }

    /// "quality now <variant|nil> offers <a,b|-> route <port|-> spatial <bool|-> ch <n|->".
    public var text: String {
        let list = offers.map { $0.isEmpty ? "none" : $0.joined(separator: ",") } ?? "-"
        return "quality now \(now ?? "nil") offers \(list) route \(port ?? "-") "
            + "spatial \(spatial.map { "\($0)" } ?? "-") ch \(channels.map { "\($0)" } ?? "-")"
    }
}
