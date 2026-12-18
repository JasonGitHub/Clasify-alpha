#if os(macOS)
import AppKit
#else
import AVFoundation
#endif
import Foundation

/// The click that the wheel and the buttons make when the Clicker setting is on.
/// The Classic click is stored as mono PCM and wrapped in a WAV header in memory.
///
/// The click plays on its own serial queue, never on the main actor (CLA-121). The first play after
/// some seconds of silence waits about 0.4 s for macOS to start the sound output. On the main actor
/// that wait froze the wheel. Now only the click is late, and a click that waited more than
/// `maxAge` is dropped, so a fast turn does not end with a burst of old clicks.
public final class Clicker: Sendable {
    public static let shared = Clicker()

    /// A click older than this when it can play is dropped.
    static let maxAge = Duration.milliseconds(100)

    private let queue = DispatchQueue(label: "Clicker", qos: .userInitiated)
    private let output = Output()

    /// Asks for one click and returns at once. It never waits for the sound output.
    public func click() {
        let asked = ContinuousClock.now
        queue.async { [output] in output.play(asked: asked) }
    }

    /// True when a click asked for at `asked` is still new enough to play at `now`.
    static func fresh(asked: ContinuousClock.Instant, now: ContinuousClock.Instant) -> Bool {
        now - asked <= maxAge
    }

    #if os(macOS)
    /// The NSSound. NSSound is not Sendable. This is safe because `Clicker` touches `Output` only
    /// in blocks on its one serial queue, so no two threads use the sound at the same time.
    private final class Output: @unchecked Sendable {
        private var sound: NSSound?
        private var made = false

        func play(asked: ContinuousClock.Instant) {
            guard Clicker.fresh(asked: asked, now: .now) else { return }
            if !made {
                sound = NSSound(data: Clicker.wav())
                made = true
            }
            // A copy, so a fast turn of the wheel can play clicks that overlap.
            (sound?.copy() as? NSSound)?.play()
        }
    }
    #else
    /// CLA-202: the same click on iOS, from the same WAV in memory. AVAudioPlayer is not
    /// Sendable. This is safe for the same reason: `Clicker` touches `Output` only in blocks on
    /// its one serial queue. The audio session belongs to the app, not to the skins.
    private final class Output: @unchecked Sendable {
        private var wav: Data?
        /// The clicks that still play. A player stops when it is let go, so it is kept until it ends.
        private var players: [AVAudioPlayer] = []

        func play(asked: ContinuousClock.Instant) {
            guard Clicker.fresh(asked: asked, now: .now) else { return }
            let wav = self.wav ?? Clicker.wav()
            self.wav = wav
            players.removeAll { !$0.isPlaying }
            // A new player for each click, so a fast turn of the wheel can play clicks that overlap.
            guard let player = try? AVAudioPlayer(data: wav) else { return }
            player.play()
            players.append(player)
        }
    }
    #endif

    static let sampleRate = 44_100

    /// Classic, reconstructed from 11 aligned wheel clicks in the reference recording.
    /// The 12 ms waveform includes the fade and gain. Keep the original sample rate.
    static let samples: [Int16] = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 0, -2, -4,
        -1, 4, 6, 0, -8, -11, -6, -2, 0, 8, 14, 16,
        30, 27, -1, -9, 34, 72, 60, 16, -18, -49, -109, -174,
        -135, 2, 103, 126, 140, 114, -12, -203, -312, -204, 89, 401,
        600, 541, 152, -419, -917, -1108, -916, -498, 42, 578, 745, 174,
        -1087, -2216, -1835, 610, 3914, 5953, 5270, 2136, -1588, -3896, -3926, -2302,
        -613, 7, -194, -462, -460, -10, 699, 731, -405, -1805, -2323, -1885,
        -1149, -241, 1458, 3805, 5261, 4476, 1655, -1788, -4196, -4492, -2697, 76,
        2348, 3127, 2340, 780, -617, -1456, -1541, -521, 1602, 3830, 4249, 1524,
        -3307, -7285, -8078, -5681, -1599, 2529, 4990, 4741, 2788, 1069, 287, -170,
        -875, -1529, -1568, -780, 951, 2986, 3941, 3644, 2880, 1379, -1456, -4952,
        -7382, -7050, -3816, 463, 3837, 5549, 5248, 2994, 33, -2265, -3328, -2741,
        -690, 1336, 1948, 1147, -183, -1302, -1954, -1947, -1095, 320, 1636, 2215,
        1908, 1151, 382, -151, -345, -388, -324, -54, 201, 261, 123, -213,
        -545, -757, -903, -841, -487, 71, 681, 1045, 994, 527, -258, -873,
        -903, -476, 103, 471, 399, 52, -309, -564, -682, -593, -64, 842,
        1524, 1510, 857, -21, -686, -977, -889, -509, -80, 284, 573, 628,
        388, -4, -411, -731, -870, -733, -268, 368, 871, 1019, 733, 141,
        -447, -782, -815, -616, -260, 265, 871, 1201, 993, 365, -391, -956,
        -1061, -737, -220, 286, 606, 650, 460, 103, -286, -504, -461, -235,
        28, 246, 395, 407, 220, -89, -361, -461, -353, -128, 83, 237,
        363, 434, 341, 88, -174, -347, -377, -217, 37, 241, 359, 348,
        157, -140, -388, -462, -353, -142, 103, 271, 255, 109, -56, -165,
        -168, -107, -15, 124, 225, 227, 170, 83, -8, -84, -156, -193,
        -168, -85, 37, 135, 174, 142, 51, -4, -16, -59, -81, -54,
        -29, -7, -24, -40, 27, 76, 55, 12, -64, -86, -6, 64,
        87, 37, -73, -104, -60, -4, 58, 72, 86, 112, 31, -73,
        -104, -123, -109, -72, -27, 65, 96, 56, 46, 9, -24, -5,
        -15, -18, -2, 21, 128, 181, 64, -76, -179, -184, -56, 46,
        100, 133, 73, 11, -18, -71, -95, -111, -103, -2, 57, 40,
        31, 11, 18, 23, -32, -28, 14, 12, 35, 44, 33, 68,
        65, 26, -16, -104, -127, -63, -27, 11, 33, 25, 57, 58,
        14, 0, -22, -20, 15, 3, -9, -11, -39, -21, 12, 8,
        -2, -31, -16, 64, 74, 13, -52, -113, -125, -98, -52, 52,
        137, 147, 125, 56, -17, -39, -50, -37, -5, 6, 36, 57,
        28, -5, -53, -94, -65, -20, 8, 7, -34, -24, 33, 58,
        78, 80, 51, 43, 24, 1, 11, -10, -49, -84, -130, -105,
        -42, -39, -36, -14, 3, 34, 18, -12, 6, 9, 30, 84,
        78, 58, 59, 55, 46, -16, -76, -30, 6, -3, -4, -20,
        -3, 41, 55, 88, 74, -20, -80, -120, -164, -154, -133, -57,
        62, 94, 75, 65, 46, 44, 27, -2, 13, 17, 1, 8,
        -5, -30, -39, -31, 9, 44, 39, 18, -13, -36, -32, -18,
        4, 25, 20, 3, -8, -6, 3, 6, 2, 0, -1, -3,
        -2, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    ]

    /// The samples as a WAV file in memory, for both platforms.
    static func wav() -> Data {
        let pcm = samples
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(pcm.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16))
        put(UInt16(1)); put(UInt16(1))  // PCM, mono
        put(UInt32(sampleRate)); put(UInt32(sampleRate * 2))  // sample rate, bytes per second
        put(UInt16(2)); put(UInt16(16))  // bytes per frame, bits per sample
        data.append(contentsOf: Array("data".utf8)); put(bytes)
        for sample in pcm { put(sample) }
        return data
    }
}
