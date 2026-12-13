import Testing
@testable import ClasifyCore

/// CLA-255: the play log's audio quality line.
@Suite struct QualityLineTests {
    @Test func anIPhoneLineHasEveryValue() {
        let line = QualityLine(now: "dolbyAtmos", offers: ["dolbyAtmos", "lossless", "lossyStereo"],
                               port: "BluetoothA2DPOutput", spatial: true, channels: 2)
        #expect(line.text == "quality now dolbyAtmos offers dolbyAtmos,lossless,lossyStereo route BluetoothA2DPOutput spatial true ch 2")
    }

    @Test func missingValuesShowAsNilOrADash() {
        // The Mac has no route; MusicKit reported no variant; the song's variants are not loaded.
        #expect(QualityLine(now: nil, offers: nil).text == "quality now nil offers - route - spatial - ch -")
    }

    @Test func aSongThatOffersNothingSaysNone() {
        let line = QualityLine(now: "lossyStereo", offers: [], port: "Speaker", spatial: false, channels: 1)
        #expect(line.text == "quality now lossyStereo offers none route Speaker spatial false ch 1")
    }

    @Test func linesWithTheSameValuesAreEqual() {
        // The player logs only when the line changes.
        #expect(QualityLine(now: "lossless", offers: nil) == QualityLine(now: "lossless", offers: nil))
        #expect(QualityLine(now: "lossless", offers: nil) != QualityLine(now: "lossyStereo", offers: nil))
    }
}
