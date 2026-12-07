import Foundation

/// Paid flow: the "Open myPod" button on the thank-you page and in the "myPod is yours" mail
/// opens `mypod://open?k=KEY`. The key joins this Mac to the purchase (`/v1/key`). The app never
/// logs or stores it.
public enum OpenLink {
    /// A key is 43 base64url characters (32 random bytes).
    public static let keyLength = 43

    /// Paid flow: the join page at its Sign in step, for "Sign in" in Settings (Jason 22:02 JST
    /// 12-07): `signin=1` added to the page's query. A URL that does not parse stays as it is.
    public static func signInPage(_ url: String) -> String {
        guard var page = URLComponents(string: url) else { return url }
        page.queryItems = (page.queryItems ?? []) + [URLQueryItem(name: "signin", value: "1")]
        return page.url?.absoluteString ?? url
    }

    /// The key of a link in the one form the server makes, or nil. Nothing else is accepted:
    /// no other host, path, user, port, fragment or query item, and no percent-encoding.
    public static func key(from url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "mypod", parts.host == "open",
              parts.percentEncodedPath.isEmpty || parts.percentEncodedPath == "/",
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
              let query = parts.percentEncodedQuery, query.hasPrefix("k=") else { return nil }
        let key = query.dropFirst(2)
        guard key.count == keyLength, key.unicodeScalars.allSatisfy(isKeyCharacter) else { return nil }
        return String(key)
    }

    static func isKeyCharacter(_ c: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(c) || ("A"..."Z").contains(c) || ("0"..."9").contains(c) || c == "-" || c == "_"
    }
}
