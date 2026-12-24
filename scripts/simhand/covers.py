#!/usr/bin/env python3
"""Hand test mode (SimHand.swift): makes the table of real albums for `-FakeMusic`.

Run by hand, never by the app or CI: python3 scripts/simhand/covers.py > /tmp/table.swift
For each search below it reads Apple's public iTunes lookup (album, artist, cover address,
tracks), then checks the cover address at 300 and 1200 px: status 200, image/jpeg, the right
pixel size. It prints the Swift table, and a check line for each album to stderr.
The repo keeps text only (addresses, names, titles): no picture or audio files.
"""
import hashlib, json, pathlib, struct, tempfile, sys, time, urllib.error, urllib.parse, urllib.request

# (search words, want): the start of the album name (None: the first result); a name that ends
# in " - Single" is the one-song album. Up to 12 tracks each.
SEARCHES = [
    ("The Beatles Abbey Road 2019 Mix", None),
    ("Adele 21", None),
    ("Taylor Swift 1989 Taylor's Version", None),
    ("The Beatles Sgt. Pepper's Lonely Hearts Club Band Super Deluxe", None),
    ("Bruce Springsteen Born to Run", "Born to Run"),
    ("Michael Jackson Thriller", None),
    ("Fleetwood Mac Rumours", None),
    ("Nirvana MTV Unplugged in New York", "MTV Unplugged"),
    ("Radiohead OK Computer", None),
    ("Daft Punk Random Access Memories", None),
    ("Coldplay Parachutes", "Parachutes"),
    ("Carole King Tapestry", "Tapestry"),
    ("Billie Eilish When We All Fall Asleep Where Do We Go", None),
    ("Paul Simon Graceland", "Graceland"),
    ("Whitney Houston Whitney", "Whitney"),
    ("Miles Davis Kind of Blue", "Kind of Blue"),
    ("Stevie Wonder Songs in the Key of Life", "Songs in the Key of Life"),
    ("ABBA Arrival", "Arrival"),
    ("Arctic Monkeys AM", "AM"),
    ("Norah Jones Feels Like Home", "Feels Like Home"),
    ("Prince Purple Rain", "Purple Rain"),
    ("David Bowie The Rise and Fall of Ziggy Stardust", "The Rise and Fall of Ziggy Stardust"),
    ("Norah Jones Come Away with Me", "Come Away with Me"),
    ("Elton John Goodbye Yellow Brick Road", "Goodbye Yellow Brick Road"),
    ("Olivia Rodrigo serena joy", "serena joy - Single"),
]

CACHE = pathlib.Path(tempfile.gettempdir()) / "simhand-lookup"
CACHE.mkdir(exist_ok=True)


def get(url):
    """The lookup allows about 20 calls a minute: a pause before each, and a wait on 403."""
    cache = CACHE / hashlib.sha1(url.encode()).hexdigest()
    if "itunes.apple.com" in url and cache.exists():
        return 200, "text/javascript", cache.read_bytes()
    req = urllib.request.Request(url, headers={"User-Agent": "simhand-covers/1"})
    for wait in (0, 30, 60, 120):
        time.sleep(wait or (4 if "itunes.apple.com" in url else 0))
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                body = r.read()
                if "itunes.apple.com" in url:
                    cache.write_bytes(body)
                return r.status, r.headers.get("Content-Type", ""), body
        except urllib.error.HTTPError as e:
            if e.code != 403 or "itunes.apple.com" not in url:
                raise
    sys.exit(f"still refused: {url}")

def jpeg_size(data):
    i = 2
    while i + 9 < len(data):
        marker, length = data[i + 1], struct.unpack(">H", data[i + 2:i + 4])[0]
        if marker in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        i += 2 + length
    return None

def swift(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')

rows = []
for words, want in SEARCHES:
    q = urllib.parse.urlencode({"term": words, "entity": "album", "limit": 10, "country": "us"})
    _, _, body = get("https://itunes.apple.com/search?" + q)
    results = json.loads(body)["results"]
    single = bool(want and want.endswith(" - Single"))
    if want:
        results = [r for r in results if (r["collectionName"].startswith(want) if single
                                          else r["collectionName"].lower().startswith(want.lower()))]
    if single:  # covers by other artists share the name
        results = [r for r in results if r["artistName"].lower() in words.lower()]
    else:
        results = [r for r in results if not r["collectionName"].endswith(" - Single")]
    clean = [r for r in results if r.get("collectionExplicitness") == "notExplicit"]
    results = clean or results  # the clean one first; the check below stops on the others
    if not results:
        sys.exit(f"no result: {words}")
    album = results[0]
    cid = album["collectionId"]
    _, _, body = get(f"https://itunes.apple.com/lookup?id={cid}&entity=song&country=us")
    tracks = [r for r in json.loads(body)["results"] if r.get("wrapperType") == "track"]
    tracks.sort(key=lambda r: (r.get("discNumber", 1), r.get("trackNumber", 0)))
    # The repo is public and the screens are shown (CTO 03:55 JST 12-24): only albums that Apple
    # marks "notExplicit" (a "cleaned" version can still hold a rude title), and no track that
    # Apple marks otherwise.
    if album.get("collectionExplicitness") != "notExplicit":
        sys.exit(f"not a clean album ({album.get('collectionExplicitness')}): {words}")
    tracks = [t for t in tracks if t.get("trackExplicitness") == "notExplicit"]
    if single:
        tracks = tracks[:1]
    elif "Abbey Road" in album["collectionName"]:
        her = [t for t in tracks if t["trackName"].startswith("Her Majesty")]
        tracks = tracks[:11] + her  # the short song (25 s) stays in the list
    else:
        tracks = tracks[:12]
    base = album["artworkUrl100"].rsplit("/", 1)[0]
    for side in (300, 1200):
        status, kind, data = get(f"{base}/{side}x{side}bb.jpg")
        size = jpeg_size(data)
        # A source smaller than the size asked comes back at its own size (Kind of Blue: 600 px),
        # and a few covers are a pixel off square (300 x 299): both as on a phone, so not larger
        # than asked is fine, and the line says so.
        ok = status == 200 and kind == "image/jpeg" and size is not None and max(size) <= side
        print(f"check {album['collectionName']}: {side} -> {status} {kind} {size} {len(data)} bytes {('ok' if size == (side, side) else 'ok, not ' + str(side) + ' square') if ok else 'FAIL'}", file=sys.stderr)
        if not ok:
            sys.exit(1)
    songs = ", ".join(f'("{swift(t["trackName"])}", {round(t["trackTimeMillis"] / 1000)})' for t in tracks)
    rows.append(f'        ("{swift(album["collectionName"])}", "{swift(album["artistName"])}", "{base}",\n         [{songs}]),')

print("\n".join(rows))
