<!--
Maintainer notes (stripped before Claude sees this file):
- Keep this file under ~100 lines. For each line, ask: would Claude make a mistake without it? If not, cut it.
- Product scope, rationale and trade-offs live in the design doc, not here. Link, don't copy.
- Add the Build and test section as soon as the Xcode project exists.
- Move rules that only apply to one area (e.g. a skin, the librespot bridge) into .claude/rules/ with `paths:` frontmatter.
- Turn multi-step procedures (e.g. cutting a release) into skills under .claude/skills/.
-->

# Clasify

Native macOS player for Spotify and Apple Music playlists and liked songs, styled after early-2000s pocket players. Apple Music is in 1.0 (Jason decided 2026-11-13 23:53 JST).

App design doc (scope, decisions, open questions): https://claude.ai/artifact/HaQUjogMQiJGJjKdAjpoY8
Server design doc (what it does, allowed tools and services): https://claude.ai/artifact/TfhRKR83y9g2NYAFHwVLyC

## Build and test

Swift 6, Xcode + Swift Package Manager; librespot (Rust) builds with cargo. Minimum macOS is 15 (Jason decided 2026-11-10 17:32 JST): the plain window style.

- `ClasifyCore/` (store and reducer) is plain Swift with no Apple UI frameworks. It builds and tests on Linux: `cd ClasifyCore && swift build -Xswiftc -warnings-as-errors && swift test -Xswiftc -warnings-as-errors`. CI runs the same on Linux (`.github/workflows/core.yml`).
- `LibrespotBridge/` is the librespot static library with its C header: `cd LibrespotBridge && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked`. CI: `.github/workflows/bridge.yml`.
- `ClasifySkins/` holds the SwiftUI skins. They depend on ClasifyCore only, never on the player or the library. It builds and tests on macOS only: `cd ClasifySkins && swift build -Xswiftc -warnings-as-errors && swift test -Xswiftc -warnings-as-errors`. Set `SNAPSHOT_DIR` to save the snapshot PNGs. CI: `.github/workflows/app.yml`, which uploads them as the `skin-snapshots` artifact.
- `Clasify.xcodeproj` builds the app from the `Clasify/` folder. New Swift files there need no project edits. CI: `.github/workflows/app.yml` on macOS runners.
- The test DMG comes from `.github/workflows/app-dmg.yml`. Each push to main that changes the app (not only workflows or docs) makes an ad-hoc signed DMG, with no secrets. A run started by hand on main makes `myPod-build-<n>-signed.dmg`, signed with Developer ID (hardened runtime) and notarized; only that job uses the GitHub environment "release" and its secrets (Jason decided 2026-11-11 23:43 JST). Neither runs on a PR. Pin its actions to full commit SHAs. Never print a secret or add `set -x` there (CLA-69).
- MusicKit works only in a build signed with the Team ID (App ID `com.cappyai.mypod` has the MusicKit service; the old `app.clasify.Clasify` is no longer used). Test Apple Music on the Mac with the signed DMG, never with the ad-hoc one.
- The app builds only on macOS. Cloud sessions run on Linux and cannot run `xcodebuild`, so say in the PR when an app change was not built or tested locally.

## Hard constraints

- IMPORTANT: the app ships only Apple frameworks and librespot. Ask before adding any package. Reasons: the app design doc.
- The server (`server/`) runs on Cloudflare Workers with no packages in its running code. Allowed services: Cloudflare, Resend, Stripe (hosted Checkout for the one-time purchase; Jason decided 2026-11-24 02:13 JST), PostHog (the website's events, with `fetch` only; Jason decided 2026-12-04 02:27 JST). Call Stripe with `fetch` and WebCrypto only, never with its package. Never send a device ID to Stripe. Allowed tools are listed in the server design doc. Ask before adding any package, tool or service.
- Swift 6 language mode, strict concurrency on, zero compiler warnings. Don't silence concurrency errors with `@unchecked Sendable` or `nonisolated(unsafe)` without a comment saying why it is safe.
- Login tokens live only in the Keychain. Crash reports and usage analytics are allowed.
- Album covers come only from Spotify's image CDN, `https://i.scdn.co/image/<coverID>`, Apple's image server (`*.mzstatic.com`, from MusicKit `Artwork` URLs), and Apple's iTunesLibrary framework for Apple Music library songs (`AppleMusicArt`), and on the iPhone the picture stored with a library song (`PhoneOwnCovers`). On the Mac, and for every Spotify cover, Clasify keeps them in memory only and never writes a cover to disk: `ArtworkLoader` uses an NSCache and a URLSession with no URL cache, and reads library covers in memory. One exception (Jason decided 2026-12-12 17:34 JST): the iPhone app keeps Apple Music covers on disk too, in its Caches folder, at most 500 MB (Jason decided 2026-12-25 16:29 JST), least recently used out first (`DiskCoverStore`, given to `ArtworkLoader` as `disk:`). And (Jason decided 2026-12-14 10:11 JST) the iPhone app writes the playing Apple Music song's cover, 252 px, to one file in the App Group container for the lock card (`LockCoverFile`), overwritten on each song and removed when no song plays. And (Jason decided 2026-12-17 19:34 JST, CLA-367) the iPhone app keeps its songs' Apple Music cover IDs (cover addresses, own-cover IDs and library song IDs only, at most 20,000 songs) in one file in its Caches folder (`coverIDs.json`, `CoverIDFile`), so covers show after a restart with no network; removed at a sign-out. And (Jason decided 2026-12-19 15:34 JST) the iPhone app keeps the small Cover Flow copies (CLA-308, 128 px, raw pixels) in one file in its Caches folder (`tinyCovers.bin`, `TinyCoverFile`), at most 2,000 copies, read at launch; if iOS removes it they are built again; removed at a sign-out. And (Jason decided 2026-12-27 17:07 JST) on the iPhone, a library song with no cover from Apple's image server shows the picture stored with the song (from iOS, in memory; kept like the other iPhone covers). A server cover always wins. The picture gets no file in the cover store; its ID goes in `coverIDs.json`, its small copy in `tinyCovers.bin`, and the playing song's in the lock card file. The Mac writes no cover and no list. Skins get covers through the `artwork` environment value and never load them.
- A new file or a new kind of stored data needs Jason's approval first. A setting the person picks in Settings does not (Jason decided 2026-12-30 14:33 JST). Stored today, all approved: login tokens in the Keychain; settings and the last song's place in UserDefaults; on the iPhone, Apple Music covers in its Caches folder (at most 500 MB), one cover ID file there (`coverIDs.json`, also own-cover IDs), one small Cover Flow copies file there (`tinyCovers.bin`), and one lock card cover file in the App Group. A new stored item is added to this list when Jason approves it. Run librespot with no credentials cache and no audio cache. Write no log files.
- The last song, its list and its place are saved in UserDefaults (`ResumeSpot`, keys `resume.*`), as IDs and whole seconds only (Jason decided 2026-12-15 13:25 JST, CLA-331). After a restart the song shows paused; the music never starts by itself.
- The library is read-only, for both services, with one exception (Jason decided 2026-12-13 22:06 JST and 2026-12-14 08:17 JST): on the iPhone, a hold of the center button on Now Playing adds the playing Apple Music song to the library with `MusicLibrary.add`, behind `Features.libraryAdd` and the store's `LibraryWriter`. Never call any other Spotify endpoint or MusicKit API that modifies playlists, liked songs or the library, and never write from the Mac.
- librespot is linked as a static Rust library over a C FFI, not run as a separate helper process.
- 1.0 plays through the Spotify desktop app, behind the `Player` protocol. Clasify starts and controls playback with Spotify Connect commands sent through the librespot session. AppleScript must never start playback or activate Spotify. Launch Spotify hidden.
- Apple Music plays through MusicKit's `ApplicationMusicPlayer`, behind the same `Player` protocol. No Music.app scripting.
- One service is active at a time. No mixed lists or queues. The hidden Spotify app does not run while Apple Music is active.
- librespot is used for login, library reads and Spotify Connect commands, not for audio. Spotify refuses audio keys to librespot (librespot#1649). No PlayPlay or other DRM work.
- Spotify library reads use librespot, with no Web API fallback. The shared Web API client ID is quota-blocked.
- Apple Music library reads use MusicKit.
- Skins are SwiftUI (Jason decided, 2026-11-04 22:58 JST). Use small AppKit wrappers only where SwiftUI cannot do the job.
- Accessibility work (VoiceOver and the like) is P4. Do not start any without Jason's approval (Jason decided 2026-12-30 14:31 JST).

## Architecture

- One store holds all app state. Only the reducer changes it. The reducer is plain Swift with no UI or engine imports.
- Skins send input actions (wheel, select, menu, play, next, prev) and render state. No logic in skins.
- All playback goes through the `Player` protocol. Code above it must not know which engine is playing. librespot is pinned to one version. librespot-core is vendored in `LibrespotBridge/vendor/librespot-core` with one patch (CLA-66: no `exit(1)` for a non-Premium account); re-apply it on update.
- EQ and spectrum are out of 1.0, because the audio does not pass through Clasify. Don't show the EQ setting. Media keys: none in Clasify; the hidden Spotify app handles them (Jason tested 2026-11-08, CLA-42 canceled). Update check: URLSession, not Sparkle.

## Testing

- Swift Testing, not XCTest.
- Every `Action` case gets a unit test.
- Tests use a fake `Player` and a fake `Library`. They never touch Spotify or the network.
- Skins get snapshot tests of their main screens, made with Apple APIs only: `ImageRenderer` for SwiftUI views, `NSView.cacheDisplay(in:to:)` for AppKit views. No snapshot-testing package. These run on macOS CI only.
- Website thread only: before a website change is shown to Jason, check every clip and animation on that page for frame rate, jumps and glare. Fix or report each fault then, not after the deploy (Jason decided 2026-12-31 18:42 JST).

## Pocket skin mockup

`project/Pocket-Full.dc.html` in Jason's design artifact (https://claude.ai/artifact/7TnGYuahnpRDkR2FFkwTHy) is the spec for 1.0 screens, actions and edge cases: login, browse, play, settings, offline, expired session. It replaces the copy in Clasify.zip. `project/Pocket-Compare.dc.html` and `project/Pocket-Compare-2.dc.html` there list the changes from the old copy, as numbered before-and-after cards. Copy its colors, fonts, sizes, spacing and radii from the inline styles into native views; don't port its HTML or JS. Keep Settings to Shuffle, Repeat, Cover Flow (Apple Music only, CLA-220), Color, Clicker, Menu Bar, Service, About and Log out: its EQ, Skin, Playback and Album Art rows are not in 1.0 (covers always show, CLA-219). If its strings say "Mixtape", the old name, use "Clasify".

## Communication

When you reply to Jason or explain something, make readability the first priority. Follow ASD-STE100 Simplified Technical English about 80% of the way:

- Keep sentences short: about 20 words for instructions and 25 for descriptions.
- Use active voice. Give one instruction per sentence.
- Use common words, and use one term for one thing. Avoid idioms and long noun stacks.
- Use exact code names, commands and technical terms as they are. Don't simplify them away.
- Give times in Japan time (JST, UTC+9), for example "18:22 JST". Convert UTC times from GitHub and CI.

## Pull requests

- One fix or feature per PR, ideally under 200 changed lines, with a description of what changed and why.
- PR titles become CHANGELOG lines, so write each title as a one-line changelog entry.
- CI must be green (zero warnings, all tests pass) before a PR merges.
- A pull request that only runs a check is closed by its owner when its result is reported (Jason decided 2026-12-30 14:00 JST).

## Code review with Codex

When you push the final head of a PR, comment `@codex review` on it. Then work through what Codex reports:

- Fix significant findings: bugs, data loss, security problems, or a mismatch with the design doc or mockup. Verify each finding against the code before you change anything.
- Don't push only for style nits. Answer them in their thread.
- If you decline a finding, say why in its thread.
- After a fix, push and comment `@codex review` again. Stop when a review has no significant findings.
- After 3 rounds that still have significant findings, stop and ask the CTO thread. The CTO decides whether to merge, fix more, or escalate to Jason.
- When Codex fails to review a commit (it refuses, errors or does not answer), the asking thread adds a checkbox (pull request + commit) to the "Codex review backlog" issue in the same turn. It removes the line when Codex has reviewed that commit and its findings are handled.

## Merging

Changes reach main in one of two modes: each PR alone (Mode 1, the default), or as a batch (Mode 2).

- Before any CI run, build or merge, check that the repository is public (`gh api repos/JasonGitHub/Clasify-alpha -q .visibility`). If it is private, stop and ask Jason. Never change it.
- Every PR is fully reviewed alone before it merges or joins a batch: Codex has reviewed its last commit and every significant finding is handled, and the CTO thread has read the diff and the review result and approved that commit.
- Mode 1 (default): a PR merges alone, after its own CI is green on the current main.
- Mode 2 (batch, to save Mac check time): the CTO thread puts fully reviewed PRs on the newest main as one set, with one check run and one Codex review of the set. It merges the set when both are clean.
- A builder thread does not merge. It pushes one final head and reports it to the CTO thread.
- A PR is ready when the CTO thread has approved its latest commit, no question for Jason is open (a new dependency, a product choice, a step that needs his Mac), a look change has the designer's MATCH, and every PR it depends on is merged or in the same set.

The CTO thread can escalate any PR to Jason. An escalated PR waits for Jason to merge it.
