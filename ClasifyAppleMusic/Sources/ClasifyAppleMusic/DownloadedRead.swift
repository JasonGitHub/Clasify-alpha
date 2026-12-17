#if os(iOS)
import ClasifyCore
import Foundation
@preconcurrency import MusicKit
import os

/// CLA-365 way A (log only, Jason "Sure" 12-17): reads which library songs, albums and
/// playlists are downloaded to this iPhone (`includeOnlyDownloadedContent`), writes one
/// `DownloadedLines.counts` line, and keeps the downloaded songs' store IDs in memory only, for
/// the "song with no network" line. It changes nothing in the library or the lists.
@MainActor public final class DownloadedRead {
    public static let shared = DownloadedRead()
    /// The downloaded songs' store IDs (`AppleMusicID.song`) from the last read that ended well.
    /// Memory only; never in a line.
    private var songs: Set<String>?
    private var running = false
    /// A read asked for while one ran (Codex on #980: the network went during the launch read).
    /// It runs once that read ends; a later ask takes its place.
    private var waiting: (why: DownloadedLines.Why, network: Bool?)?

    /// Starts one read off the main actor. While one runs, the ask waits and runs after it. It
    /// gives up after `DownloadedLines.timeout`; a read that ends later is not used.
    public func run(why: DownloadedLines.Why, network: Bool?) {
        guard !running else {
            waiting = (why, network)
            return
        }
        running = true
        let started = ContinuousClock.now
        Task {
            let outcome = await Self.readWithLimit()
            if let ids = outcome.ids { songs = ids }
            PlayLog.shared.add(DownloadedLines.counts(songs: outcome.songs, albums: outcome.albums, playlists: outcome.playlists,
                                                      ms: PlayLog.ms(since: started), result: outcome.result,
                                                      why: why, network: network))
            running = false
            if let next = waiting {
                waiting = nil
                run(why: next.why, network: next.network)
            }
        }
    }

    /// Whether the song (a store ID) is in the last read's set; nil before a read gave one.
    /// A song from a playlist that has a catalog ID gives "no" even when its library copy is downloaded.
    public func downloaded(_ trackID: String) -> Bool? { songs.map { $0.contains(trackID) } }

    private struct Outcome: Sendable {
        var songs, albums, playlists: Int?
        var ids: Set<String>?
        var result: DownloadedLines.Result
        static func ended(_ result: DownloadedLines.Result) -> Outcome { Outcome(result: result) }
    }

    /// The read, or "timed out" when the limit comes first. MusicKit may not stop on a cancel, so
    /// the two race outside a task group (a group would wait for a read that hangs).
    private nonisolated static func readWithLimit() async -> Outcome {
        await withCheckedContinuation { (done: CheckedContinuation<Outcome, Never>) in
            let once = OSAllocatedUnfairLock<CheckedContinuation<Outcome, Never>?>(initialState: done)
            @Sendable func finish(_ outcome: Outcome) {
                once.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }?.resume(returning: outcome)
            }
            let reading = Task.detached(priority: .utility) { finish(await Self.read()) }
            Task.detached(priority: .utility) {
                try? await Task.sleep(for: DownloadedLines.timeout)
                reading.cancel()
                finish(.ended(.timedOut))
            }
        }
    }

    /// Three downloaded-only library reads, every batch. Only counts and IDs leave this function.
    private nonisolated static func read() async -> Outcome {
        do {
            var songRequest = MusicLibraryRequest<Song>()
            songRequest.includeOnlyDownloadedContent = true
            let songs = try await all(songRequest.response().items)
            var albumRequest = MusicLibraryRequest<MusicKit.Album>()
            albumRequest.includeOnlyDownloadedContent = true
            let albums = try await all(albumRequest.response().items).count
            var listRequest = MusicLibraryRequest<MusicKit.Playlist>()
            listRequest.includeOnlyDownloadedContent = true
            let playlists = try await all(listRequest.response().items).count
            return Outcome(songs: songs.count, albums: albums, playlists: playlists,
                           ids: Set(songs.map { AppleMusicID.song($0.id) }), result: .ok)
        } catch {
            return .ended(.failed)
        }
    }

    private nonisolated static func all<Item: MusicItem>(_ first: MusicItemCollection<Item>) async throws -> [Item] {
        var batch = first
        var items = Array(batch)
        while batch.hasNextBatch, let next = try await batch.nextBatch() {
            items += next
            batch = next
        }
        return items
    }
}
#endif
