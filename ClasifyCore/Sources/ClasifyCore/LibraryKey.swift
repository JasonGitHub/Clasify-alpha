import Foundation

/// A key that names one library song by its title, artist and album, so that two lists of the
/// same library can be matched when their IDs differ (Apple Music covers, CLA-103). Case,
/// accents, full-width letters and outer spaces do not count.
public enum LibraryKey {
    public static func of(title: String, artist: String, album: String?) -> String {
        [title, artist, album ?? ""].map(fold).joined(separator: "\u{1F}")
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension CoverURL {
    /// An Apple Music artwork URL template (`.../{w}x{h}bb.jpg`) filled for a square cover of
    /// `size` pixels. nil when the result is not an address that `url(for:)` allows.
    public static func apple(template: String, size: Int) -> String? {
        let filled = template.replacingOccurrences(of: "{w}", with: "\(size)").replacingOccurrences(of: "{h}", with: "\(size)")
            .replacingOccurrences(of: "{c}", with: "bb").replacingOccurrences(of: "{f}", with: "jpg")
        return url(for: filled) == nil ? nil : filled
    }

    /// The cover address of a MusicKit Artwork URL made for `size` pixels, or nil:
    /// - the URL itself, when `url(for:)` allows it (https on `*.mzstatic.com`: catalog items);
    /// - for a library item's `musicKit://artwork/...` URL, the https template in its `aat`
    ///   query item, filled for `size`. Its `fat` item (a local file) is never used, so an
    ///   item with only a local picture, or none, gets nil: covers come only from Apple's server.
    public static func artwork(_ artworkURL: URL, size: Int) -> String? {
        if url(for: artworkURL.absoluteString) != nil { return artworkURL.absoluteString }
        guard let aat = URLComponents(url: artworkURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "aat" })?.value else { return nil }
        return apple(template: aat, size: size)
    }
}

/// CLA-220: the Apple Music catalog playlist that a library playlist came from.
public enum CatalogPlaylist {
    /// The catalog ID (`pl.…`) in a library playlist's play parameters, as JSON, or nil for a
    /// playlist the user made. The Apple Music API names it "globalId"; "catalogId" is read too.
    public static func id(playParameters json: [String: Any]) -> String? {
        for key in ["globalId", "catalogId"] {
            if let id = json[key] as? String, id.hasPrefix("pl.") { return id }
        }
        return nil
    }

    /// CLA-235: the cover templates in an Apple Music API answer for catalog playlists
    /// (`GET /v1/catalog/{storefront}/playlists?ids=...`), by playlist ID: each item's
    /// `attributes.artwork.url`, an https template on Apple's image server. MusicKit's own
    /// `Playlist` gives the catalog playlists a `musicKit://artwork` URL that `CoverURL` rejects
    /// (build 29). Items with no artwork, and an answer that does not decode, give nothing.
    public static func artworkTemplates(fromResponse data: Data) -> [String: String] {
        struct Answer: Decodable {
            struct Item: Decodable { let id: String; let attributes: Attributes? }
            struct Attributes: Decodable { let artwork: Art? }
            struct Art: Decodable { let url: String? }
            let data: [Item]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return [:] }
        var templates: [String: String] = [:]
        for item in answer.data {
            if let url = item.attributes?.artwork?.url, !url.isEmpty { templates[item.id] = url }
        }
        return templates
    }
}
