import AppKit
import ClasifyAppleMusic
import ClasifyCore
import ClasifyShell
import ClasifySkins
import QuartzCore
import os
import SwiftUI

/// The Help menu: How to Use Clasify in place of the default item. macOS keeps its Search
/// field at the top.
struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .help) {
            // Card CG.1 (391, 392): a light bulb on How to Use, none on Report a Problem, a line between.
            Button(HowToUse.title, systemImage: "lightbulb") { openWindow(id: HowToUseWindow.id) }
            Divider()
            #if STORE
            // The store app has no activation, so no server report: a mail, as on the phone (card CX).
            Button(ReportProblem.title + "…") { AppModel.openFeedbackMail() }
            #else
            Button(ReportProblem.title + "…") { ReportProblemWindow.show() }  // card CG, 381
            #endif
        }
    }
}

/// File › Close, ⌘W (Jason OK 15:49 JST 11-22). On the device window it hides myPod as a menu
/// bar icon click on a shown myPod does (`.closeWindow`, then `DeviceWindow.hide()`); the menu
/// bar icon and the Dock icon bring it back. ⌘W acts on the key window, so How to Use and
/// Report a Problem close as usual.
struct CloseCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .saveItem) {
            Button("Close") { DeviceWindow.close(store: model.store) }
                .keyboardShortcut("w")
        }
    }
}

/// TEMPORARY: a View menu item that switches to the test window. Remove it with TestWindow.swift.
/// CLA-191: only with the `testwindow.on` test switch on.
struct DebugCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        if model.testWindowOn {
            CommandGroup(after: .toolbar) {
                Toggle("Show Test Window", isOn: $model.showsTestWindow)
                    .keyboardShortcut("t", modifiers: [.command, .option])
            }
        }
    }
}
