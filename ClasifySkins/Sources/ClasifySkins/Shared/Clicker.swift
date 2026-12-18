#if os(macOS)
import AppKit
#else
import AVFoundation
#endif
import Foundation

/// The Click lab (Jason's TestFlight test, 12-18): shown only behind the hidden switch
/// `clicklab.on`; remove before 1.0.
/// Speaker-only calibration. Measurements are dB levels for the same click at 5%, 10%, ... 100%.
public struct ClickCalibration: Sendable, Equatable {
    public enum Mode: String, CaseIterable, Sendable { case original, reference, compensated }
    public var mode: Mode = .original
    public var target = 0.35
    public var readings = "" {
        didSet { levels = Self.parse(readings) }
    }
    private var levels: [Double]?
    public init() {}

    private static func parse(_ readings: String) -> [Double]? {
        let fields = readings.split { $0.isWhitespace || $0 == "," }
        let values = fields.compactMap { Double($0) }
        guard fields.count == 20, values.count == 20, values.allSatisfy({ $0.isFinite }),
              zip(values, values.dropFirst()).allSatisfy({ $0.0 <= $0.1 }),
              values[0] < values[19] else { return nil }
        return values
    }

    public var measured: Bool { levels != nil }

    public func gain(volume: Double, speaker: Bool) -> Float {
        guard speaker, mode == .compensated else { return 1 }
        guard volume > 0 else { return 0 }
        guard target > 0, volume > target else { return 1 }
        // Only an audition aid until the device has been measured.
        guard let levels else { return readings.isEmpty ? Float(target / volume) : 1 }
        func level(_ fraction: Double) -> Double {
            let index = min(19.0, max(0.0, 20 * fraction - 1))
            let i = min(18, Int(index))
            return levels[i] + (index - Double(i)) * (levels[i + 1] - levels[i])
        }
        return Float(pow(10.0, (level(target) - level(volume)) / 20))
    }

    /// The click player's volume: nil (the player keeps its own, as before the lab) unless the
    /// lab chose Compensated.
    public func playerVolume(volume: Double, speaker: Bool) -> Float? {
        mode == .compensated ? gain(volume: volume, speaker: speaker) : nil
    }
}

/// The click that the wheel and the buttons make when the Clicker setting is on.
/// Both platforms synthesize Classic once and reuse its mono PCM samples.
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
    /// The Click lab only (behind `clicklab.on`). With the lab never shown it is never called,
    /// and every click plays as before.
    public func calibrate(_ settings: ClickCalibration) {
        queue.async { [output] in output.calibration = settings }
    }

    /// CLA-202: the same click on iOS, from the same WAV in memory. AVAudioPlayer is not
    /// Sendable. This is safe for the same reason: `Clicker` touches `Output` only in blocks on
    /// its one serial queue. The audio session belongs to the app, not to the skins.
    private final class Output: @unchecked Sendable {
        var calibration = ClickCalibration()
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
            if calibration.mode == .compensated {
                let session = AVAudioSession.sharedInstance()
                let outputs = session.currentRoute.outputs
                let speaker = outputs.count == 1 && outputs.first?.portType == .builtInSpeaker
                if let volume = calibration.playerVolume(volume: Double(session.outputVolume), speaker: speaker) {
                    player.volume = volume
                }
            }
            player.play()
            players.append(player)
        }
    }
    #endif

    static let sampleRate = 44_100

    /// Gaussian-windowed sinusoids fitted offline to the approved Classic click.
    /// Each tone has a center and standard deviation in ms, frequency in kHz,
    /// and cosine and sine gains at the center. No recorded samples are bundled.
    private static let tones: [(center: Double, width: Double, frequency: Double, cosine: Double, sine: Double)] = [
        (0.35802960, 0.20708009, 3.96497973, 0.00525337, -0.00101276),
        (0.65110606, 0.23768208, 2.33886938, -0.00911630, -0.00410461),
        (0.79482264, 0.20415081, 6.95108171, 0.00030604, 0.00036174),
        (0.87801977, 0.20253373, 9.83651260, 0.00013188, -0.00162244),
        (1.54710550, 0.27712171, 8.66344314, 0.00860029, 0.00617206),
        (1.54884852, 0.71373679, 15.03479690, -0.00009394, 0.00019817),
        (1.57582712, 0.13136737, 6.07565637, -0.06920006, 0.06735143),
        (1.75890063, 0.21279658, 4.15300363, 0.08950312, -0.08661428),
        (1.93007389, 0.38407196, 13.97870115, 0.00054012, -0.00029100),
        (2.02461208, 0.12510045, 8.52272888, 0.00401916, -0.03122397),
        (2.24592889, 0.42375423, 12.13957221, -0.00153112, 0.00041716),
        (2.24704785, 0.76302058, 1.53028565, -0.00205402, -0.02902113),
        (2.43028483, 0.59642675, 5.43810101, 0.01011755, -0.09332888),
        (2.43952499, 0.66329096, 8.86804227, -0.01477152, -0.00408610),
        (2.43996581, 0.92466950, 2.40177602, -0.01404653, -0.04220705),
        (2.47527505, 0.22718891, 7.48405587, -0.02573507, -0.03385303),
        (2.55690477, 0.57233784, 11.35759783, -0.00370578, 0.00299947),
        (2.65900577, 0.17389812, 15.25391939, 0.00053840, -0.00039889),
        (2.85291113, 0.28082623, 3.97721349, 0.14312871, 0.08532749),
        (3.03790444, 0.14935772, 13.10122593, -0.00095748, 0.00316608),
        (3.08211263, 1.37558529, 0.89999790, -0.00054758, 0.00052893),
        (3.39557915, 0.32407913, 10.68098462, 0.00050693, 0.00102021),
        (3.42975536, 1.24949537, 3.98016785, -0.01793219, 0.00101948),
        (3.70349509, 0.16647929, 15.27670580, 0.00061371, 0.00017997),
        (3.85054443, 0.72121619, 1.50717539, -0.00210264, -0.00683645),
        (4.02500384, 0.09608136, 14.57158648, 0.00047030, -0.00041705),
        (4.07518090, 1.75694082, 4.57818709, -0.03044366, 0.01604017),
        (4.23971683, 0.15335527, 8.04767401, 0.00712943, 0.00369173),
        (4.34129213, 0.43632668, 5.59620240, 0.01113117, 0.00069194),
        (4.36883368, 0.34569162, 11.56791273, 0.00031181, -0.00074753),
        (4.91411741, 1.74910885, 2.83074077, -0.00201583, 0.00307769),
        (4.98433727, 0.10819604, 6.62209265, -0.00144322, -0.00915859),
        (5.61472491, 0.17774580, 8.59586574, -0.00035954, 0.00177386),
        (5.77019571, 0.19399773, 12.35153289, -0.00025927, -0.00038109),
        (5.89049246, 1.19062583, 4.54953881, -0.01142231, -0.00332802),
        (6.06860061, 0.28138514, 5.62821403, -0.00216989, 0.00433894),
        (6.11718999, 0.11294981, 3.66289714, -0.01015121, 0.00703881),
        (6.56321436, 0.28463113, 8.42001102, -0.00036859, 0.00054620),
        (6.75693963, 0.37899119, 3.27752090, -0.00236538, -0.00502225),
        (7.00587272, 0.07474771, 5.66989574, -0.00531830, 0.00136860),
        (7.22031114, 0.36162897, 15.28627435, 0.00027784, 0.00045024),
        (7.55516035, 2.87167501, 10.77526664, 0.00028825, 0.00003586),
        (7.59461840, 0.59389054, 1.66757300, 0.00047524, 0.00044833),
        (7.79313621, 0.12716061, 5.43154649, -0.00943646, -0.00658669),
        (7.79969475, 0.21972681, 5.75600263, 0.00533086, 0.00116505),
        (7.81515777, 0.42681811, 15.30529359, -0.00057158, -0.00095515),
        (8.22935394, 0.41688468, 15.30970439, 0.00073576, -0.00061415),
        (8.46598929, 1.48242499, 9.70116962, -0.00003944, -0.00020370),
        (8.50109614, 0.11939138, 3.85031474, -0.00291849, -0.00271968),
        (8.58510346, 0.90148800, 8.37416564, 0.00058577, -0.00019117),
        (8.98495500, 0.28521411, 15.26343684, 0.00036360, -0.00006167),
        (9.25709649, 0.16218308, 4.47759300, 0.00377550, 0.00225021),
        (9.50139926, 1.41825153, 10.50604453, -0.00017755, -0.00010070),
        (9.56806519, 0.48574101, 6.99646834, -0.00048377, -0.00065469),
        (9.66159147, 0.89046184, 1.11681514, -0.00003737, -0.00056818),
        (9.92044911, 0.31033805, 2.07405245, 0.00065927, -0.00255103),
        (10.17419349, 0.35685562, 11.47976649, 0.00026289, -0.00006522),
        (10.17952691, 0.27684977, 15.26641777, -0.00004631, 0.00041410),
        (10.27998073, 0.15440904, 4.12762802, -0.00124572, 0.00112288),
        (10.46122001, 0.35261482, 8.40387059, -0.00022717, -0.00082810),
        (10.63775747, 0.26132324, 15.28026779, 0.00034310, -0.00032440),
        (10.79367191, 0.09126617, 3.38070444, -0.00557446, -0.00126666),
        (11.01992609, 0.12371136, 0.79163737, 0.00063275, -0.00169434),
        (11.30660250, 0.12273812, 5.57385219, 0.00102034, -0.00099533),
    ]

    /// Render once on first use. The fit covers 528 frames at 44.1 kHz.
    static let samples: [Int16] = {
        let count = 528
        let rate = Double(sampleRate)
        return (0..<count).map { i -> Int16 in
            let time = 1000 * Double(i) / rate
            var value = 0.0
            for tone in tones {
                let offset = time - tone.center
                let u = offset / tone.width
                let phase = 2 * Double.pi * tone.frequency * offset
                let wave = tone.cosine * cos(phase) + tone.sine * sin(phase)
                value += exp(-0.5 * u * u) * wave
            }
            // The fit includes a quadratic taper over the first and last 0.45 ms.
            let edge = Double(min(i, count - 1 - i))
            let fade = min(1.0, edge * 1000 / (rate * 0.45))
            let pcm = 32768.0 * fade * fade * value
            return Int16(clamping: Int(pcm.rounded()))
        }
    }()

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
