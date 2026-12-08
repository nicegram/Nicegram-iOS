import AccountContext
import AsyncDisplayKit
import Display
import FeatAssistant
import Foundation
import HorizontalTabsComponent
import NavigationBarComponent
import NGData
import NGKeywords
import NGStrings
import UIKit

// Nicegram Assistant
/// A hosted node, not the bar's custom content: the bar takes a tap on custom content itself, and the button has a
/// long-press menu of its own (CLC:505-510).
public func makeChatListNicegramHeaderButton() -> NavigationBarComponent.Button {
    NavigationBarComponent.Button(
        id: "nicegram",
        content: .node(NicegramButtonNode()),
        action: { _ in }
    )
}
//

// Nicegram FolderForKeywords
/// CLCN:1725-1728.
public func chatListNicegramShowsFolderForKeywords(
    context: AccountContext,
    hasKeywords: Bool
) -> Bool {
    let shows = getNicegramSettings().keywords.show[context.account.peerId.toInt64()] ?? true
    return shows && hasKeywords
}

/// CLCN:1762-1789. It opens a screen; it is no folder page.
public func chatListNicegramKeywordsTab(
    context: AccountContext,
    navigationController: NavigationController
) -> HorizontalTabsComponent.Tab {
    HorizontalTabsComponent.Tab(
        id: AnyHashable("folderForKeywords"),
        content: .title(
            HorizontalTabsComponent.Tab.Title(
                text: l("NicegramKeywords.TitleNoEmoji"),
                entities: [],
                enableAnimations: false
            )
        ),
        badge: nil,
        action: {
            Task { @MainActor in
                openFolderForKeywords(
                    context: context,
                    navigationController: navigationController
                )
            }
        },
        contextAction: nil,
        deleteAction: nil
    )
}
//

// Nicegram HiddenChats
/// CLC:4991-4993.
public func chatListNicegramAssistantButtonView(in view: UIView) -> UIView? {
    view.viewWithTag(AssistantButton.tag)
}
//
