import ClasifyCore
import SwiftUI

/// Skins 4 (#1170, plan part 8): the inner album screen's bottom bar. Red stub: draws nothing yet.
struct InnerBar: View {
    let state: AppState
    let measures: InnerMeasures
    var input: @MainActor (Action) -> Void = { _ in }

    var body: some View { EmptyView() }
}

/// Shuffle and Repeat, top right of the song page. Red stub: draws nothing yet.
struct InnerMixButtons: View {
    let state: AppState
    var input: @MainActor (Action) -> Void = { _ in }

    var body: some View { EmptyView() }
}
