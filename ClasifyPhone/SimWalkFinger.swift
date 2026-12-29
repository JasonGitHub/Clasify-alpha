#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import UIKit

/// CLA-414, check only: a made finger on the click wheel. The walk's own steps go straight to the store, so
/// they miss the wheel's press look, its drag and its lift. This one goes through UIKit, with the calls that
/// touch test tools use. Every call checks that the system has it; the log says when one is missing.
@MainActor final class WalkFinger {
    private let touch = UITouch(), window: UIWindow
    private(set) var missing: [String] = []

    init(at point: CGPoint, in window: UIWindow) {
        self.window = window
        set("setWindow:", window)
        integer("setTapCount:", 1)
        place(point, first: true)
        let hit = window.hitTest(point, with: nil)
        set("setView:", hit)
        flag("_setIsFirstTouchForView:", true)
        flag("setIsTap:", false)
        responder(hit, point)
        send(.began)
    }

    func move(to point: CGPoint) { place(point, first: false); send(.moved) }
    func lift() { send(.ended) }

    // iOS 18 and later: SwiftUI's gestures sit on a responder that is not a view.
    private func responder(_ hit: UIView?, _ point: CGPoint) {
        guard let hit, let kind = NSClassFromString("_UIHitTestContext") as? NSObject.Type else { missing.append("context"); return }
        typealias Make = @convention(c) (AnyObject, Selector, CGPoint, CGFloat) -> Unmanaged<AnyObject>?
        let make = NSSelectorFromString("contextWithPoint:radius:"), test = NSSelectorFromString("_hitTestWithContext:")
        guard kind.responds(to: make), let imp = kind.method(for: make), hit.responds(to: test) else { missing.append("hit test"); return }
        let context = unsafeBitCast(imp, to: Make.self)(kind, make, window.convert(point, to: hit), 0)?.takeUnretainedValue()
        guard let found = hit.perform(test, with: context)?.takeUnretainedValue() else { missing.append("responder"); return }
        if !(found is UIView) { set("_setResponder:", found) }
        PlayLog.shared.add("simwalk finger: on \(type(of: hit)) and \(type(of: found))")
    }

    private func place(_ point: CGPoint, first: Bool) {
        typealias Call = @convention(c) (AnyObject, Selector, CGPoint, Bool) -> Void
        call(touch, "_setLocationInWindow:resetPrevious:", Call.self) { $0(touch, $1, point, first) }
    }

    private func send(_ phase: UITouch.Phase) {
        integer("setPhase:", phase.rawValue)
        typealias Time = @convention(c) (AnyObject, Selector, Double) -> Void
        call(touch, "setTimestamp:", Time.self) { $0(touch, $1, ProcessInfo.processInfo.systemUptime) }
        let app = UIApplication.shared, get = NSSelectorFromString("_touchesEvent")
        guard app.responds(to: get), let event = app.perform(get)?.takeUnretainedValue() as? UIEvent else { missing.append("_touchesEvent"); return }
        typealias Plain = @convention(c) (AnyObject, Selector) -> Void
        call(event, "_clearTouches", Plain.self) { $0(event, $1) }
        if let hid = Self.hid(at: touch.location(in: window), phase: phase) {
            typealias Set = @convention(c) (AnyObject, Selector, UnsafeRawPointer) -> Void
            let raw = UnsafeRawPointer(hid.toOpaque())
            call(touch, "_setHidEvent:", Set.self) { $0(touch, $1, raw) }
            call(event, "_setHIDEvent:", Set.self) { $0(event, $1, raw) }
            hid.release()
        } else { missing.append("hid") }
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject, Bool) -> Void
        call(event, "_addTouch:forDelayedDelivery:", Add.self) { $0(event, $1, touch, false) }
        app.sendEvent(event)
    }

    private func set(_ name: String, _ value: AnyObject?) {
        typealias Call = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
        call(touch, name, Call.self) { $0(touch, $1, value) }
    }

    private func integer(_ name: String, _ value: Int) {
        typealias Call = @convention(c) (AnyObject, Selector, Int) -> Void
        call(touch, name, Call.self) { $0(touch, $1, value) }
    }

    private func flag(_ name: String, _ value: Bool) {
        typealias Call = @convention(c) (AnyObject, Selector, Bool) -> Void
        call(touch, name, Call.self) { $0(touch, $1, value) }
    }

    private func call<F>(_ object: NSObject, _ name: String, _ kind: F.Type, _ body: (F, Selector) -> Void) {
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector), let imp = object.method(for: selector) else {
            if !missing.contains(name) { missing.append(name) }
            return
        }
        body(unsafeBitCast(imp, to: F.self), selector)
    }

    // The hardware event under a touch, as a hand with one finger.
    private static func hid(at p: CGPoint, phase: UITouch.Phase) -> Unmanaged<AnyObject>? {
        typealias Hand = @convention(c) (UnsafeRawPointer?, UInt64, UInt32, UInt32, UInt32, UInt32, UInt32, Double, Double, Double,
                                         Double, Double, UInt8, UInt8, UInt32) -> UnsafeMutableRawPointer?
        typealias Finger = @convention(c) (UnsafeRawPointer?, UInt64, UInt32, UInt32, UInt32, Double, Double, Double, Double, Double,
                                           Double, Double, Double, Double, Double, UInt8, UInt8, UInt32) -> UnsafeMutableRawPointer?
        typealias SetInt = @convention(c) (UnsafeRawPointer, UInt32, Int) -> Void
        typealias Append = @convention(c) (UnsafeRawPointer, UnsafeRawPointer, UInt32) -> Void
        guard let kit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
              let a = dlsym(kit, "IOHIDEventCreateDigitizerEvent"), let b = dlsym(kit, "IOHIDEventCreateDigitizerFingerEventWithQuality"),
              let c = dlsym(kit, "IOHIDEventSetIntegerValue"), let d = dlsym(kit, "IOHIDEventAppendEvent") else { return nil }
        let now = mach_absolute_time(), on: UInt8 = phase == .ended ? 0 : 1, shown: UInt32 = 0xB0019
        guard let hand = unsafeBitCast(a, to: Hand.self)(nil, now, 3, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 1, 0),
              let finger = unsafeBitCast(b, to: Finger.self)(nil, now, 1, 2, phase == .moved ? 4 : 3, Double(p.x), Double(p.y), 0, 0, 0,
                                                             5, 5, 1, 1, 1, on, on, 0) else { return nil }
        let number = unsafeBitCast(c, to: SetInt.self)
        number(hand, shown, 1)
        number(finger, shown, 1)
        unsafeBitCast(d, to: Append.self)(hand, finger, 0)
        Unmanaged<AnyObject>.fromOpaque(finger).release()
        return Unmanaged<AnyObject>.fromOpaque(hand)
    }
}
#endif
