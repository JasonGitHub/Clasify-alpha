import SwiftUI

/// CLA-414, check only, never to merge: what the wheel's drag does differently in one arm of the turn check.
public enum WheelArm: String, CaseIterable {
    /// The drag as built.
    case built
    /// The wheel does not tilt at all: `lean` never changes.
    case noTilt
    /// The tilt is set without `withAnimation`.
    case plainTilt
    /// The steps go out one turn of the main queue after the event.
    case later
    /// The steps go out in a transaction with animations disabled.
    case ownTransaction
    /// The tilt and the steps go out in one `withAnimation` block.
    case oneBlock
    /// `lean` changes as built, but nothing draws it.
    case noEffect
    /// The drag as built, once more, last: the order of the arms does not make the result.
    case builtAgain

    @MainActor public static var now = WheelArm.built

    @MainActor static func tilt(_ animation: Animation?, _ change: () -> Void) {
        switch now {
        case .noTilt: break
        case .plainTilt: change()
        default: withAnimation(animation) { change() }
        }
    }

    @MainActor static func steps(_ send: @escaping @MainActor () -> Void) {
        switch now {
        case .later: DispatchQueue.main.async { send() }
        case .ownTransaction:
            var own = Transaction()
            own.disablesAnimations = true
            withTransaction(own) { send() }
        default: send()
        }
    }
}
