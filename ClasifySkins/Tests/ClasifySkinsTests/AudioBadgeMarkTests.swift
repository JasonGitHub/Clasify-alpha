import ClasifyCore
import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-272: the three marks parse to paths inside their view boxes, and the parser draws less,
/// with no crash, on short or bad data.
@Suite(.timed) struct AudioBadgeMarkTests {
    @Test(arguments: [
        ("wave", WaveMark.fillPath, WaveMark.viewBox),
        ("dolby atmos", DolbyAtmosMark.fillPath, DolbyAtmosMark.viewBox),
        ("dolby audio", DolbyAudioMark.fillPath, DolbyAudioMark.viewBox),
        ("dolby audio lines", DolbyAudioMark.linePath, DolbyAudioMark.viewBox),
    ])
    func eachMarkParsesInsideItsViewBox(name: String, path: Path, viewBox: CGRect) {
        #expect(!path.isEmpty, "\(name)")
        let box = path.boundingRect
        // The Dolby traces start 4.1 units above their view box, which cuts them as the pictures do.
        #expect(viewBox.insetBy(dx: -5, dy: -5).contains(box), "\(name): \(box)")
        #expect(box.width > viewBox.width * 0.9 || name.hasSuffix("lines"), "\(name): \(box)")
    }

    @Test func theParserTakesShortAndBadData() {
        #expect(SVGPathText.path("").isEmpty)
        #expect(SVGPathText.path("M1").isEmpty)  // one number: no point
        #expect(SVGPathText.path("L1 2Z").isEmpty)  // no start point
        #expect(SVGPathText.path("V3H4C1 2 3").isEmpty)
        let short = SVGPathText.path("M0 0L10 0L5C1 2 3 4 5Z")  // an odd number and a short curve are left out
        #expect(short.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 0))
        let curve = SVGPathText.path("M0 0C0 10 10 10 10 0V-5H0Z")
        #expect(curve.boundingRect.minY == -5 && curve.boundingRect.maxX == 10)
    }
}

/// #806: the mark fades in as a late cover does; it goes at once, and Reduce Motion has no fade.
@MainActor @Test func audioBadgeFadesInOnlyWhenAMarkArrives() {
    #expect(PocketNowPlaying.coverFade == .easeInOut(duration: 0.2))
    for badge in AudioBadge.allCases {
        #expect(PocketNowPlaying.badgeFade(badge, reduceMotion: false) == PocketNowPlaying.coverFade)
        #expect(PocketNowPlaying.badgeFade(badge, reduceMotion: true) == nil)
    }
    #expect(PocketNowPlaying.badgeFade(nil, reduceMotion: false) == nil)
}
