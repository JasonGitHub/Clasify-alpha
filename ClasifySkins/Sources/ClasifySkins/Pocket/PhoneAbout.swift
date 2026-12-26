import ClasifyCore
import SwiftUI

/// #1312 (Jason's BUILD OK 17:29 JST 12-24; spec design-review/iphone-cx/about-remake, mock
/// version 1798100942-f697): the iPhone About. "myPod", then label and value rows (Songs, Albums,
/// Playlists, Version, Service, Wheel, Model), Report a Problem, and at the end Cappy, "Made with
/// ♥ by Cappy" and the legal lines, centered in the last screen. The same 3 wheel stops as before
/// (`AppState.aboutStatusStep`, `aboutLastStep`). The Mac keeps `PocketAbout`.
struct PhoneAbout: View {
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    @Environment(\.aboutCountsFade) private var countsFade
    @Environment(\.aboutBarReady) private var barReadyOverride
    @Environment(\.pocketPalette) private var palette
    let state: AppState
    @State private var barReady = false

    var body: some View {
        let layout = Layout(view: screenHeight - 19, founder: state.founderEdition)
        let off = state.top.off
        ZStack(alignment: .topLeading) {
            page(layout)
                .frame(width: Pocket.screenWidth, height: layout.page, alignment: .top)
                .animation(.easeOut(duration: 0.15)) { $0.offset(y: -layout.stop(off)) }
            scrollBar(layout, off)
        }
        .frame(width: Pocket.screenWidth, height: layout.view, alignment: .topLeading)
        .clipped()
        .task(id: state.aboutAt) {
            barReady = false
            try? await Task.sleep(for: .seconds(0.3))
            barReady = true
        }
    }

    /// The rows, top to bottom: label, value (nil: a count not known yet).
    var rows: [(String, String?)] { Self.rows(state) }

    nonisolated static func rows(_ state: AppState) -> [(String, String?)] {
        let counts = state.aboutCounts
        func number(_ n: Int?) -> String? { n.map { Self.number($0) } }
        var rows: [(String, String?)] = [("Songs", number(counts.songs)), ("Albums", number(counts.albums)),
                                         ("Playlists", number(counts.playlists)), ("Version", Labels.aboutVersion(in: state)),
                                         ("Service", state.words.service)]
        if !state.founderEdition {  // founders: the gold line
            rows.append(state.features.bodyBuild ? ("Body", state.shownBuild.rawValue) : ("Wheel", state.wheelColor.rawValue))  // CLA-408
        }
        rows.append(("Model", "myPod for iPhone"))
        return rows
    }

    /// "2,481", as the mock: grouped with commas, whatever the phone's language.
    nonisolated static func number(_ n: Int) -> String {
        n.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
    }

    private func page(_ layout: Layout) -> some View {
        ZStack(alignment: .top) {
            PocketAbout.engraved(Text("myPod"), PocketType(18, bold: true), height: 23, palette.aboutName.fill)
                .shadow(color: palette.plateBelow, radius: 0, y: 1)
                .shadow(color: palette.plateAbove, radius: 0, y: -0.5)
                .offset(y: layout.name)
            if state.founderEdition {
                PhoneAboutGold(openedAt: state.aboutAt).offset(y: layout.gold)  // part 3: founders only
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                valueRow(row.0, row.1, count: i < 3).offset(y: layout.rows + CGFloat(i) * Layout.row)
            }
            PocketRow(text: .init(label: "Report a Problem", opens: true), selected: state.top.off == AppState.aboutStatusStep, scrolls: true)
                .offset(y: layout.report)
            PhoneAboutEnd(state: state, cappy: Layout.cappySize).offset(y: layout.cappy)
        }
    }

    /// A label and its value on one baseline: the built row type (13 bold ink), the value 12 bold
    /// blue, 14 from the right. A count not known yet shows the built loading shape at the value's
    /// place, one width for all, and the number fades in over it in 0.2 s (Jason 18:08 JST 12-24).
    private func valueRow(_ label: String, _ value: String?, count: Bool) -> some View {
        let known = value != nil
        let override = count ? countsFade : nil  // the test fade: only the three counts
        let fade = override ?? (known ? 1 : 0)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).pocketFont(Pocket.rowType).lineLimit(1)
            Spacer(minLength: 0)
            ZStack(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
                Text(value ?? "0").pocketFont(12, bold: true).foregroundStyle(palette.value).opacity(value == nil ? 0 : fade)
                if override != nil || !known {
                    TextLineShape(size: 12, bold: true, width: Self.shapeWidth, color: palette.shapeFirst, alignment: .trailing)
                        .overlay { sweep.mask { TextLineShape(size: 12, bold: true, width: Self.shapeWidth, color: .black, alignment: .trailing) } }
                        .opacity(1 - fade)
                }
            }
            .animation(.easeInOut(duration: Self.countFade), value: known)
        }
        .foregroundStyle(palette.ink)
        .padding(.leading, 9)
        .padding(.trailing, 14)
        .frame(width: Pocket.screenWidth, height: Layout.row)
    }

    /// The count shape's one width, and the number's fade in over it.
    static let shapeWidth: CGFloat = 30, countFade = 0.2

    /// The built light sweep of the loading screens, over the count shapes.
    private var sweep: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil)) { context in
            LoadingSweep(phase: LoadArrival.phase(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate))
        }
    }

    /// The built auto-hide: the bar shows 0.3 s after About opens, while a step's 1.5 s
    /// (`scrollUntil`) runs; the reducer sets `scrollUntil` back to 0 after it.
    nonisolated static func barShows(ready: Bool, scrollUntil: Double) -> Bool { ready && scrollUntil > 0 }

    /// The built scroll bar: 3 wide, its part of the 4 pt shorter track as the view over the page.
    /// The track is the view's height less 4, not a GeometryReader's: in the ZStack beside the
    /// taller page, a reader got the page's height (the bar filled the view, Designer 3's check).
    private func scrollBar(_ layout: Layout, _ off: Int) -> some View {
        let track = layout.view - 4, part = layout.view / layout.page
        return Capsule().fill(palette.scrollBar)
            .frame(width: 3, height: track * part)
            .offset(y: track * (1 - part) * layout.stop(off) / max(layout.stop(state.aboutLastStep), 1))
            .animation(.easeOut(duration: 0.15), value: off)
            .frame(width: 3, height: track, alignment: .top)
            .padding(.vertical, 2)
            .padding(.trailing, 1.5)
            .frame(maxWidth: .infinity, alignment: .topTrailing)
            .opacity(Self.barShows(ready: barReadyOverride ?? barReady, scrollUntil: state.scrollUntil) ? 1 : 0)
            .animation(.easeInOut(duration: 0.4), value: Self.barShows(ready: barReadyOverride ?? barReady, scrollUntil: state.scrollUntil))
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Snapshot tests only (#1312): how far About's counts have faded in over their shapes, 0 to
    /// 1, for a still of the crossfade. Nil in the app: the shapes and numbers follow the counts.
    @Entry var aboutCountsFade: Double? = nil
    /// Snapshot tests only (#1312): About's scroll bar as if its 0.3 s wait after open had passed,
    /// for a still of the bar (an `ImageRenderer` runs no task). Nil in the app.
    @Entry var aboutBarReady: Bool? = nil
}
