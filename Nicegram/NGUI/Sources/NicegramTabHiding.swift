import AccountContext
import Foundation
import NGData
import NGStrings
import SwiftSignalKit
import TelegramUIPreferences
import UndoUI

public enum NicegramTabToHide {
    case contacts
    case calls
    case news
}

/// A tab's long-press "Hide … Tab": turns the tab's own setting off (Calls' is upstream's), refreshes the tab bar and
/// toasts where to turn it back on. The toast has no action: opening Nicegram Settings from an upstream controller has
/// no existing route.
public func nicegramHideTab(_ tab: NicegramTabToHide, context: AccountContext) {
    switch tab {
    case .contacts:
        NGSettings.showContactsTab = false
    case .calls:
        let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, {
            $0.withUpdatedShowTab(false)
        }).start()
    case .news:
        NGSettings.showNewsTab = false
    }
    updateTabs(with: context)

    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    // mainWindow, not controller.present: after the tab is hidden its controller's view leaves the hierarchy and its
    // `window` is nil, which silently dropped the toast on every later hide. elevatedLayout lifts it above the tab bar.
    context.sharedContext.mainWindow?.present(UndoOverlayController(
        presentationData: presentationData,
        content: .info(title: nil, text: l("NiceFeatures.Tabs.HideToast"), timeout: nil, customUndoText: nil),
        elevatedLayout: true,
        animateInAsReplacement: false,
        action: { _ in false }
    ), on: .root)
}
