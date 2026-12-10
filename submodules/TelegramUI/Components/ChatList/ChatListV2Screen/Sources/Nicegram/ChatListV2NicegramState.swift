import Combine
import Display
import FeatKeywords
import Foundation
import NGData
import SwiftSignalKit
import TelegramCore

/// The screen's Nicegram subscriptions, as `ChatListV2LifecycleState` holds the prompts'.
final class ChatListV2NicegramState {
    private var cancellables: Set<AnyCancellable> = []
    private(set) var hasKeywords = false
}

extension ChatListV2NicegramState {
    func start(screen: ChatListV2Screen) {
        self.subscribeVisibility(screen: screen)
        self.subscribeKeywords(screen: screen)
        self.subscribeCurrentFolder(screen: screen)
    }
}

private extension ChatListV2NicegramState {
    /// CLC:408-413.
    func subscribeVisibility(screen: ChatListV2Screen) {
        screen.isVisiblePublisher
            .sink { [weak screen] isVisible in
                screen?.shared.nicegramSources.setVisible(isVisible)
            }
            .store(in: &self.cancellables)
    }

    /// CLC:416-425.
    func subscribeKeywords(screen: ChatListV2Screen) {
        KeywordsModule.shared.hasKeywordsUseCase()(with: screen.context.account.peerId.toInt64())
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak screen] hasKeywords in
                guard let self, self.hasKeywords != hasKeywords else {
                    return
                }

                self.hasKeywords = hasKeywords
                screen?.headerContentUpdated(transition: .immediate)
            }
            .store(in: &self.cancellables)
    }

    /// Writes the current folder down as the legacy list does on a switch (CLC:695-709), for the app to reopen on. The
    /// sink runs on every value after the screen's first: a switch, and each folders emission's re-set of the current
    /// host. The first value is where the screen started, its root page's host: not a switch, and written it would
    /// overwrite the remembered folder before the list reads it.
    func subscribeCurrentFolder(screen: ChatListV2Screen) {
        screen.shared.currentHost.get()
            .toPublisher()
            .dropFirst()
            .sink { host in
                let folderId = host.chatListFilter?.id ?? -1
                if NGSettings.lastFolder != folderId {
                    NGSettings.lastFolder = folderId
                }
            }
            .store(in: &self.cancellables)
    }
}
