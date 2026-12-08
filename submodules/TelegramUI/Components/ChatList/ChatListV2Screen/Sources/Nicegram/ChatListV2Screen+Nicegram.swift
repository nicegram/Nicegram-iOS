import AccountContext
import ChatListUI
import ChatListV2Model
import Display
import NGData
import TooltipUI

extension ChatListV2Screen {
    /// The legacy list waits for All Chats to be ready and then switches (CLC:732-745); v2 starts on the folder.
    func nicegramRememberedFolder(in order: [ChatListV2FolderId]) -> ChatListV2FolderId? {
        guard NGSettings.rememberFolderOnExit, NGData.isPremium(), NGSettings.lastFolder != -1 else {
            return nil
        }

        let folder = ChatListV2FolderId.filter(NGSettings.lastFolder)
        return order.contains(folder) ? folder : nil
    }
}

// Nicegram HiddenChats
extension ChatListV2Screen {
    /// CLC:4963-4989.
    public func showTooltipOnAssistantButton(text: String) {
        // While search is open the header is faded and moved above the screen but still holds the button: the tip
        // would point at no visible button.
        guard !self.isSearchActive, let button = chatListNicegramAssistantButtonView(in: self.view) else {
            return
        }

        let tooltipRect = button.convert(button.bounds, to: self.view)
        let tooltipScreen = TooltipScreen(
            account: self.context.account,
            sharedContext: self.context.sharedContext,
            text: .markdown(text: text),
            balancedTextLayout: true,
            style: .default,
            location: .point(tooltipRect, .top),
            displayDuration: .infinite,
            shouldDismissOnTouch: { _, _ in
                .dismiss(consume: false)
            }
        )

        self.present(tooltipScreen, in: .current)
    }
}
//
