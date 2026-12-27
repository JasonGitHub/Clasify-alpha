import ClasifyCore
import Foundation
// MusicKit's request and item types are not Sendable in the macOS 15 SDK. This file uses them
// only on the main actor.
@preconcurrency import MusicKit

/// What `EnginePlayer` needs from MusicKit, one member for each call that it makes. The apps use
/// `MusicKitEngine`; a test gives a fake one. A protocol over the player alone is not enough:
/// a test cannot make a MusicKit `Song`, so the song and the queue entry are types of the engine.
@MainActor public protocol MusicEngine: AnyObject {
    associatedtype Song
    associatedtype Entry
    /// MusicKit's own collection, not a copy.
    associatedtype Entries: Collection where Entries.Element == Entry, Entries.Index == Int

    // The player.
    func prepareToPlay() async throws
    func play() async throws
    func pause()
    func stop()
    func skipToNextEntry() async throws
    func skipToPreviousEntry() async throws
    var playbackTime: Double { get set }
    /// Sets the time off the main actor (CLA-238, `SeekOwner`): it can take seconds.
    var setTimeOffMain: @Sendable (Double) -> Void { get }
    var isPreparedToPlay: Bool { get }
    var status: MusicKit.MusicPlayer.PlaybackStatus { get }
    var audioVariant: AudioVariant? { get }
    /// The player's shuffle off (CLA-233: our own order, `QueueOrder`), then its repeat mode.
    func setModes(_ mode: ClasifyCore.RepeatMode)

    // The queue.
    func setQueue(_ songs: [Song], startingAt first: Song)
    var entries: Entries { get }
    var currentEntry: Entry? { get }
    /// Adds after the last entry, in place.
    func append(_ songs: [Song])
    /// Puts `songs` in place of all entries after `index`.
    func replace(after index: Int, with songs: [Song])
    /// Takes out all entries before `index`.
    func remove(before index: Int)

    // An entry.
    func entryID(_ entry: Entry) -> String
    func entryTitle(_ entry: Entry) -> String
    func subtitle(_ entry: Entry) -> String?
    /// The entry's song, nil while MusicKit has not resolved it.
    func songOf(_ entry: Entry) -> Song?

    // A song.
    func songID(_ song: Song) -> String
    /// Our store ID.
    func storeID(_ song: Song) -> String
    func catalogID(_ song: Song) -> String?
    /// The keys that can name one song: its MusicKit ID, its catalog ID, its ISRC, and last its
    /// title with its artist.
    func keys(_ song: Song) -> SongKeys
    func songTitle(_ song: Song) -> String
    func duration(_ song: Song) -> Double?
    func hasPlayParameters(_ song: Song) -> Bool
    func audioVariants(_ song: Song) -> [String]?
    /// CLA-352 (log only).
    func kind(_ song: Song) -> Character

    // The library.
    func songs(for context: String) async -> [Song]?
    func song(_ id: String) async throws -> Song?
    /// CLA-302: the playing entry's song, for the library add.
    func see(_ entry: Entry?, song: Song?, track: String?)
    /// CLA-321 (log only): the started song's facts, after its start.
    func afterStart(_ id: Int, _ song: Song, failed: Bool) async
    var checksInFlight: Int { get }
}

/// The player of both apps.
public typealias AppleMusicPlayer = EnginePlayer<MusicKitEngine>

extension EnginePlayer where Engine == MusicKitEngine {
    public convenience init(volume: (any OutputVolume)?) { self.init(engine: MusicKitEngine(), volume: volume) }
}

/// MusicKit itself: each member is one call. It reads `ApplicationMusicPlayer.shared` at each
/// call and not before, so a Spotify user never starts it.
public final class MusicKitEngine: MusicEngine {
    public typealias Song = MusicKit.Song
    public typealias Entry = ApplicationMusicPlayer.Queue.Entry

    init() {}

    private var player: ApplicationMusicPlayer { ApplicationMusicPlayer.shared }

    public func prepareToPlay() async throws { try await player.prepareToPlay() }
    public func play() async throws { try await player.play() }
    public func pause() { player.pause() }
    public func stop() { player.stop() }
    public func skipToNextEntry() async throws { try await player.skipToNextEntry() }
    public func skipToPreviousEntry() async throws { try await player.skipToPreviousEntry() }
    public var playbackTime: Double {
        get { player.playbackTime }
        set { player.playbackTime = newValue }
    }
    public let setTimeOffMain: @Sendable (Double) -> Void = { ApplicationMusicPlayer.shared.playbackTime = $0 }
    public var isPreparedToPlay: Bool { player.isPreparedToPlay }
    public var status: MusicKit.MusicPlayer.PlaybackStatus { player.state.playbackStatus }
    public var audioVariant: AudioVariant? { player.state.audioVariant }
    public func setModes(_ mode: ClasifyCore.RepeatMode) {
        player.state.shuffleMode = .off  // CLA-233: our own order (`QueueOrder`)
        player.state.repeatMode = switch mode {
        case .off: MusicKit.MusicPlayer.RepeatMode.none
        case .one: .one
        case .all: .all
        }
    }

    public func setQueue(_ songs: [Song], startingAt first: Song) {
        player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: first)
    }
    public var entries: ApplicationMusicPlayer.Queue.Entries { player.queue.entries }
    public var currentEntry: Entry? { player.queue.currentEntry }
    public func append(_ songs: [Song]) {
        player.queue.entries.append(contentsOf: songs.map { Entry($0) })
    }
    public func replace(after index: Int, with songs: [Song]) {
        let queue = player.queue
        queue.entries.replaceSubrange(queue.entries.index(after: index)..<queue.entries.endIndex, with: songs.map { Entry($0) })
    }
    public func remove(before index: Int) {
        let queue = player.queue
        queue.entries.removeSubrange(queue.entries.startIndex..<index)
    }

    public func entryID(_ entry: Entry) -> String { entry.id }
    public func entryTitle(_ entry: Entry) -> String { entry.title }
    public func subtitle(_ entry: Entry) -> String? { entry.subtitle }
    public func songOf(_ entry: Entry) -> Song? {
        if case .song(let song) = entry.item { return song }
        return nil
    }

    public func songID(_ song: Song) -> String { song.id.rawValue }
    public func storeID(_ song: Song) -> String { AppleMusicID.song(song.id) }
    public func catalogID(_ song: Song) -> String? { AppleMusicReads.catalogID(song) }
    public func keys(_ song: Song) -> SongKeys {
        SongKeys(
            ids: [song.id.rawValue] + (AppleMusicReads.catalogID(song).map { [$0] } ?? []),
            isrc: song.isrc, title: song.title, artist: song.artistName)
    }
    public func songTitle(_ song: Song) -> String { song.title }
    public func duration(_ song: Song) -> Double? { song.duration }
    public func hasPlayParameters(_ song: Song) -> Bool { song.playParameters != nil }
    public func audioVariants(_ song: Song) -> [String]? { song.audioVariants?.map { String(describing: $0) } }
    public func kind(_ song: Song) -> Character {
        QueueKinds.kind(song.id.rawValue, playlistOnly: AppleMusicReads.playlistOnly.contains(song.id))
    }

    public func songs(for context: String) async -> [Song]? { await AppleMusicReads.songs(for: context) }
    public func song(_ id: String) async throws -> Song? { try await AppleMusicReads.song(id) }
    public func see(_ entry: Entry?, song: Song?, track: String?) {
        AppleMusicReads.playing.see(entry: entry?.id, item: song, track: track)
    }

    /// CLA-321 study 2 (log only): the started song's facts once its start ended, and after a
    /// failed start (once per failed load, `checked`) one timed catalog read of the same song, to
    /// see if Apple's servers answer then. Its answer goes to the log line only.
    private var checked = OncePerLoad()
    private let log = PlayLog.shared
    /// The checks still running, for the next "prepare start" line: a check that runs beside a
    /// new start is no cause of it.
    public private(set) var checksInFlight = 0
    public func afterStart(_ id: Int, _ song: Song, failed: Bool) async {
        guard log.isOn else { return }
        // After a good start, the two library reads wait until the song plays, never beside the start.
        if !failed { try? await Task.sleep(for: .seconds(2)) }
        var library = MusicLibraryRequest<Song>()
        library.filter(matching: \.id, equalTo: song.id)
        let inLibrary = (try? await library.response()).map { !$0.items.isEmpty }
        var downloaded: Bool?
        #if os(iOS)
        if inLibrary == true {
            library.includeOnlyDownloadedContent = true
            downloaded = (try? await library.response()).map { !$0.items.isEmpty }
        }
        #endif
        log.add(AudioLogLines.song(load: id, library: inLibrary, downloaded: downloaded))
        guard failed, checked.first(id) else { return }
        // A song not in the library came from the catalog: its ID is the catalog ID.
        let catalogID = inLibrary == false ? song.id.rawValue : AppleMusicReads.catalogID(song)
        let started = ContinuousClock.now
        let outcome: ProbeOutcome
        checksInFlight += 1
        defer { checksInFlight -= 1 }
        if let catalogID {
            do {
                let items = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(catalogID)).response().items
                outcome = items.isEmpty ? .notFound : .found
            } catch {
                let ns = error as NSError
                outcome = .error(domain: ns.domain, code: ns.code)
            }
        } else {
            outcome = .noCatalogID
        }
        log.add(AudioLogLines.probe(load: id, ms: PlayLog.ms(since: started), outcome: outcome))
    }
}
