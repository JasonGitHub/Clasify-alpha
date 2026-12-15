import Foundation

/// CLA-250, CLA-333: the album key of an Apple Music playlist song that is not in the library
/// (`AppleMusicReads.track`), and the artist line of such an album.
///
/// Such a song has no album ID without one more read per song, so its album is keyed by the
/// album title and the song's cover picture: the songs of one release share it. Keyed by the
/// song's artist line (before CLA-333), a classical release whose songs credit different players
/// ("Eldbjørg Hemsing & Norwegian String Quintet", "Eldbjørg Hemsing, Louisa Tuck & Tim
/// Allhoff") showed as one album for each line.
public enum OutsideAlbum {
    /// Between the album title and the rest of the key (`AppleMusicID.nameKeySeparator`).
    public static let separator = "\u{1F}"
    /// Before the picture in a key, so it can never be read as an artist line.
    public static let pictureMark = "picture:"

    /// The key after `applemusic:album:`: the album title and the song's cover picture
    /// (`picture`), or, for a song with no picture there, the title and the song's artist line,
    /// as before CLA-333.
    public static func key(title: String, artist: String, cover: String?) -> String {
        title + separator + (picture(cover).map { pictureMark + $0 } ?? artist)
    }

    /// True for a key with a picture: its rest is not an artist line.
    public static func hasPicture(_ key: String) -> Bool {
        key.contains(separator + pictureMark)
    }

    /// The cover picture's place on Apple's image server, without the host and the size. The
    /// cover addresses come from `CoverURL.artwork`, which fills the template's last part with the
    /// size: "https://is1-ssl.mzstatic.com/image/thumb/<place>/300x300bb.jpg", and the same picture
    /// on another server ("is4-ssl") or at another size ("640x640bb.jpg"). Nil for any other
    /// address, or one whose last part is not a size: then the key stays as before.
    public static func picture(_ cover: String?) -> String? {
        guard let cover, let url = URL(string: cover), let host = url.host, host.hasSuffix(".mzstatic.com") else { return nil }
        var parts = url.path.split(separator: "/").map(String.init)
        guard let last = parts.last, last.range(of: #"^[0-9]+x[0-9]+[a-z]*\.[a-z]+$"#, options: .regularExpression) != nil else { return nil }
        parts.removeLast()
        return parts.isEmpty ? nil : parts.joined(separator: "/")
    }

    /// CLA-333 (plan b): the album that an artist-line album ID (title, separator, artist line,
    /// as before CLA-333) moved to: the album keyed by a picture, with the same title, that holds
    /// a song with that artist line. Nil for an ID with a picture, an ID that is not of this form,
    /// or when no such album is in `tracks`. A saved resume spot, an open album panel and Cover
    /// Flow's middle album use it, so they stay on the same album when its key moved.
    public static func moved(_ id: String, in tracks: [Track]) -> String? {
        guard !hasPicture(id), let cut = id.range(of: separator) else { return nil }
        let head = id[..<cut.upperBound] + pictureMark
        let line = id[cut.upperBound...]
        return tracks.lazy.compactMap { track -> String? in
            guard let album = track.album, album.id.hasPrefix(head), (album.artist ?? track.artist) == line else { return nil }
            return album.id
        }.first
    }

    /// CLA-333 (plan b): the places in `tracks` of the songs of album `id`: those with that album
    /// ID, else those of the album the ID moved to (`moved`).
    public static func songs(of id: String, in tracks: [Track]) -> [Int] {
        let own = tracks.indices.filter { tracks[$0].album?.id == id }
        guard own.isEmpty, let moved = moved(id, in: tracks) else { return own }
        return tracks.indices.filter { tracks[$0].album?.id == moved }
    }

    /// CLA-333 (plan b, CTO on #916): for a picture-key album ID that no song in `tracks` carries
    /// yet (a resume spot saved in an earlier run, read at app start before any catalog cover is
    /// known this run), the places of the songs that may be its songs: the same album title, with
    /// a key that has no picture. Empty for an ID with no picture.
    public static func sameTitle(_ id: String, in tracks: [Track]) -> [Int] {
        guard hasPicture(id), let cut = id.range(of: separator) else { return [] }
        let head = id[..<cut.upperBound]
        return tracks.indices.filter { i in
            guard let album = tracks[i].album else { return false }
            return album.id.hasPrefix(head) && !hasPicture(album.id)
        }
    }

    /// CLA-333 (Codex on #916): after the songs of `sameTitle` got their catalog covers, the
    /// songs of album `id`: those with its ID, else the songs with its title that still have no
    /// picture (their read failed). A song that got another picture is another release.
    public static func afterCoverRead(_ id: String, in tracks: [Track]) -> [Int] {
        let own = songs(of: id, in: tracks)
        return own.isEmpty ? sameTitle(id, in: tracks) : own
    }

    /// CLA-340 (Codex on #917): the songs that join the picture-key album whose songs are at
    /// `places` in `tracks` by artist line, as `LibraryJoin` joins an owned song with no usable
    /// picture: the same album title, a key with no picture, and the artist line of one of its
    /// songs (the album such an ID moved to, `moved`). Each song once: not the same song as one
    /// at `places`. Their places, in `tracks` order; empty when the album has no picture.
    public static func joinedByLine(_ places: [Int], in tracks: [Track]) -> [Int] {
        guard let id = places.first.flatMap({ tracks[$0].album?.id }), hasPicture(id),
              let cut = id.range(of: separator) else { return [] }
        let head = id[..<cut.upperBound]
        let known = places.map { tracks[$0] }
        let lines = Set(known.map { $0.album?.artist ?? $0.artist })
        return tracks.indices.filter { i in
            let track = tracks[i]
            guard let album = track.album, album.id.hasPrefix(head), !hasPicture(album.id),
                  lines.contains(album.artist ?? track.artist) else { return false }
            return !known.contains { LibraryJoin.sameSong($0, track) }
        }
    }

    /// CLA-333 proof for the play log, counts only (no names, no IDs): of the songs in `tracks`
    /// whose album is keyed here, how many albums are keyed by a picture and how many by an
    /// artist line; how many titles have more than one picture (a release whose songs would
    /// carry different pictures splits; small is good); and how many pictures carry more than
    /// one artist line (the albums CLA-333 joins).
    public static func countLine(_ tracks: [Track]) -> String {
        var byPicture = Set<String>(), byArtist = Set<String>()
        var pictures: [String: Set<String>] = [:], lines: [String: Set<String>] = [:]
        for track in tracks {
            guard let album = track.album, let cut = album.id.range(of: separator) else { continue }
            let title = String(album.id[..<cut.lowerBound])
            guard hasPicture(album.id) else {
                byArtist.insert(album.id)
                continue
            }
            byPicture.insert(album.id)
            pictures[title, default: []].insert(album.id)
            lines[album.id, default: []].insert(album.artist ?? track.artist)
        }
        let titles = pictures.values.filter { $0.count > 1 }.count
        let joined = lines.values.filter { $0.count > 1 }.count
        return "outside albums: \(byPicture.count) by picture, \(byArtist.count) by artist line, "
            + "\(titles) titles with more than one picture, \(joined) pictures with more than one artist line"
    }

    /// The artist line of an album whose songs carry `lines`, in album order: the line when all
    /// songs carry the same one; else the names at the start of every line ("A & B", "A, C & D",
    /// "A, B, E" give "A"), names being the parts between ", " and " & ", compared with no regard
    /// to case or accents, as the first song writes them; else (no shared name) the first song's
    /// line. So a name that every song carries whole ("Simon & Garfunkel") is never cut.
    public static func artist(_ lines: [String]) -> String? {
        guard let first = lines.first else { return nil }
        if lines.allSatisfy({ $0 == first }) { return first }
        let split = lines.map(names)
        let lead = split[0]
        var shared = 0
        while shared < lead.count, split.allSatisfy({ $0.count > shared && same($0[shared].name, lead[shared].name) }) { shared += 1 }
        guard shared > 0 else { return first }
        return String(first[..<lead[shared - 1].end])
    }

    /// The names in an artist line, each with where it ends in the line.
    private static func names(_ line: String) -> [(name: String, end: String.Index)] {
        var found: [(name: String, end: String.Index)] = []
        var start = line.startIndex, i = line.startIndex
        while i < line.endIndex {
            let rest = line[i...]
            let cut = rest.hasPrefix(", ") ? 2 : rest.hasPrefix(" & ") ? 3 : 0
            if cut > 0 {
                found.append((line[start..<i].trimmingCharacters(in: .whitespaces), i))
                i = line.index(i, offsetBy: cut)
                start = i
            } else {
                i = line.index(after: i)
            }
        }
        found.append((line[start...].trimmingCharacters(in: .whitespaces), line.endIndex))
        return found
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
