// CLA-196 (the window frame test): captures the myPod windows, and nothing else, in a fixed
// screen area round the device window, at up to 60 frames a second, for a number of seconds.
// Each frame is a PNG named with its number and its time on the host clock (the app's
// `CACurrentMediaTime`). The area outside the app's windows is magenta.
// Usage: capture <out dir> <seconds>. Prints one CAPTURE line with the area, in points from the
// top left of the screen. Exits 2 when the screen capture is refused or there is no window.
import CoreGraphics
import CoreImage
import CoreMedia
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

// Unbuffered, so the lines reach the log even if the process dies.
setvbuf(stdout, nil, _IONBF, 0)
// A command-line tool must connect to the window server before ScreenCaptureKit
// (CGS_REQUIRE_INIT). Asking for the main display does that.
print("CAPTURE start display=\(CGMainDisplayID())")
let arguments = CommandLine.arguments
guard arguments.count == 3, let seconds = Double(arguments[2]) else {
    print("usage: capture <out dir> <seconds>")
    exit(1)
}
let out = URL(fileURLWithPath: arguments[1], isDirectory: true)
let bundleID = "com.cappyai.mypod"
/// Room round the window at the start: the window grows by up to 200 pt for a turn.
let margin = 260.0

/// Writes the frames, one at a time, on its own queue. Only that queue touches `count`.
final class Saver: NSObject, SCStreamOutput, @unchecked Sendable {
    let out: URL
    let context = CIContext()
    let writes = DispatchQueue(label: "frame-test.writes")
    var count = 0

    init(out: URL) { self.out = out }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, buffer.isValid,
              let infos = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = infos.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixels = buffer.imageBuffer
        else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        let image = CIImage(cvPixelBuffer: pixels)
        guard let picture = context.createCGImage(image, from: image.extent) else { return }
        writes.async {
            let name = String(format: "f%05d_%.4f.png", self.count, time)
            self.count += 1
            let url = self.out.appendingPathComponent(name)
            guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
            CGImageDestinationAddImage(file, picture, nil)
            CGImageDestinationFinalize(file)
        }
    }
}

func run() async throws {
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    print("CAPTURE step content")
    // The app can take some seconds to show its window on a slow runner: look for 20 s.
    var content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    var windows = content.windows.filter { $0.owningApplication?.bundleIdentifier == bundleID }
    for _ in 0..<40 where windows.isEmpty {
        try await Task.sleep(for: .milliseconds(500))
        content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        windows = content.windows.filter { $0.owningApplication?.bundleIdentifier == bundleID }
    }
    guard let window = windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
          let app = window.owningApplication,
          let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) })
    else {
        print("CAPTURE error: no myPod window on screen (windows: \(content.windows.count))")
        exit(2)
    }
    // The area, in the display's own points from its top left.
    let local = window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY).insetBy(dx: -margin, dy: -margin)
    let area = local.intersection(CGRect(x: 0, y: 0, width: display.frame.width, height: display.frame.height)).integral
    let config = SCStreamConfiguration()
    config.sourceRect = area
    config.width = Int(area.width)
    config.height = Int(area.height)
    config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    config.showsCursor = false
    config.pixelFormat = kCVPixelFormatType_32BGRA
    // `SCStreamConfiguration.backgroundColor` does not keep its color (run 4 crashed in
    // `backgroundColor` on a freed color), so `magenta` is kept alive to the end of the run.
    let magenta = CGColor(red: 1, green: 0, blue: 1, alpha: 1)
    config.backgroundColor = magenta
    config.queueDepth = 8
    print(String(
        format: "CAPTURE area=%.1f,%.1f,%.1fx%.1f display=%.1f,%.1f,%.1fx%.1f window=%.1f,%.1f,%.1fx%.1f",
        area.minX + display.frame.minX, area.minY + display.frame.minY, area.width, area.height,
        display.frame.minX, display.frame.minY, display.frame.width, display.frame.height,
        window.frame.minX, window.frame.minY, window.frame.width, window.frame.height))
    print("CAPTURE step stream")
    let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
    let saver = Saver(out: out)
    let stream = SCStream(filter: filter, configuration: config, delegate: nil)
    try stream.addStreamOutput(saver, type: .screen, sampleHandlerQueue: DispatchQueue(label: "frame-test.frames"))
    try await stream.startCapture()
    print("CAPTURE step started")
    try await Task.sleep(for: .seconds(seconds))
    try await stream.stopCapture()
    withExtendedLifetime(magenta) {}
    saver.writes.sync {}
    print("CAPTURE frames=\(saver.count)")
}

do {
    try await run()
} catch {
    print("CAPTURE error: \(error)")
    exit(2)
}
