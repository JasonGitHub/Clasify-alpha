import ClasifyCore
import Foundation
import StoreKit

/// #1360 (Jason's OK 22:31 JST 12-25): asks StoreKit once at launch when the person first got
/// the app, for the founder's gold line on About (`Founder`). `AppTransaction.shared` only: it
/// never prompts, and `refresh()`, which shows Apple's sign-in prompt, is never called. Only a
/// verified answer counts; an error, no network with no cache, or an unverified answer is "not
/// known". The answer goes to the store in memory only: nothing is stored, nothing is sent.
@MainActor
enum PhoneFounder {
    /// `-FounderEdition YES` or `NO` (the Simulator, Xcode's scheme): the answer, with no StoreKit.
    static var forced: Bool? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-FounderEdition"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1] == "YES"
    }

    static func ask(_ store: ClasifyCore.Store) {
        if let yes = forced {
            store.send(.appFirstGot(yes ? .distantPast : Founder.cutoff, sandbox: false))
            return
        }
        Task { [weak store] in
            var date: Date?, sandbox = false
            if case .verified(let transaction)? = try? await AppTransaction.shared {
                date = transaction.originalPurchaseDate
                sandbox = transaction.environment != .production  // TestFlight, Xcode: the 2013 date
            }
            store?.send(.appFirstGot(date, sandbox: sandbox))
        }
    }
}
