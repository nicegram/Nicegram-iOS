import AccountContext
import Combine
import FeatChatListWidget
import FeatHiddenChats
import FeatPinnedChats
import Foundation
import NGCore
import SwiftSignalKit
import TelegramCore

/// One chat list screen's Nicegram data sources, for chat list v2's pages. The legacy list reads the same sources in
/// `ChatListNode` and `ChatListControllerImpl.chatListNicegramData` (CLC:2893-2909); a copy, so that the fallback screen
/// is not edited.
public final class ChatListNicegramSources {
    private let hiddenChats: AnyPublisher<[HiddenChat], Never>
    private let isVisibleSubject = CurrentValueSubject<Bool, Never>(false)
    private let pinnedChats: AnyPublisher<[PinnedChatToDisplay], Never>
    private let widgetHeight: AnyPublisher<Double, Never>

    public init() {
        // CLN:2556-2559.
        self.hiddenChats = HiddenChatsContainer.shared.getChatsToHideUseCase().publisher()

        // CLC:2897-2902.
        self.pinnedChats = PinnedChatsContainer.shared.getPinnedChatsToDisplayUseCase()
            .publisher(isViewVisible: self.isVisibleSubject.eraseToAnyPublisher())
            .saveAndShare(initialValue: [])

        // CLN:2563-2566.
        self.widgetHeight = ChatListWidgetModule.shared.chatListWidgetViewModel().$viewState
            .map { Double($0.height) }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
}

public extension ChatListNicegramSources {
    var isVisible: Bool {
        self.isVisibleSubject.value
    }

    /// The screen's visibility, for what counts its views again when the screen turns visible.
    var isVisiblePublisher: some Publisher<Bool, Never> {
        self.isVisibleSubject
    }

    /// CLC:2910-2916: the three are told together.
    func setVisible(_ isVisible: Bool) {
        self.isVisibleSubject.send(isVisible)

        ChatListWidgetModule.shared.chatListWidgetViewModel().set(isViewVisible: isVisible)
        PinnedChatsContainer.shared.pinnedBannerManager().set(isViewVisible: isVisible)
    }

    /// Away from the root a page gets the hidden chats only. The legacy list subscribes every node to the pinned chats
    /// and drops the rows there (CLN:2646-2660), loading an ad for a forum that never shows it.
    func pageValues(for location: ChatListControllerLocation) -> Signal<ChatListNicegramPageValues, NoError> {
        guard case .chatList(.root) = location else {
            return self.hiddenValues.toSignal().skipError()
        }

        // CLN:2548-2553.
        let pinnedItems = self.pinnedChats
            .removeDuplicates()
            .map { Array($0.reversed()) }

        return pinnedItems
            .combineLatestThreadSafe(self.widgetHeight, self.hiddenValues)
            .map { pinnedItems, widgetHeight, hiddenValues in
                ChatListNicegramPageValues(
                    hiddenPeerIds: hiddenValues.hiddenPeerIds,
                    pinnedItems: pinnedItems,
                    widgetHeight: widgetHeight
                )
            }
            .eraseToAnyPublisher()
            .toSignal()
            .skipError()
    }
}

private extension ChatListNicegramSources {
    var hiddenValues: AnyPublisher<ChatListNicegramPageValues, Never> {
        self.hiddenChats
            .map { hiddenChats in
                ChatListNicegramPageValues(
                    hiddenPeerIds: Set(hiddenChats.map { EnginePeer.Id.Id._internalFromInt64Value($0.id) }),
                    pinnedItems: [],
                    widgetHeight: 0.0
                )
            }
            .eraseToAnyPublisher()
    }
}

/// The Nicegram values one chat list page builds its rows from.
public struct ChatListNicegramPageValues: Equatable {
    /// The ids `HiddenChat.id` holds: a peer's id without its namespace (`PeerId.id`), which is what the legacy
    /// predicate compares (CLN:2672-2678). A hidden channel or group would never match a packed `PeerId` made from it.
    public let hiddenPeerIds: Set<EnginePeer.Id.Id>
    public let pinnedItems: [PinnedChatToDisplay]
    public let widgetHeight: Double
}

public extension ChatListNicegramPageValues {
    /// CLN:2646-2660: in a folder, only the pinned chats that show in all folders.
    func inFolder(_ isFolder: Bool) -> ChatListNicegramPageValues {
        if isFolder {
            return ChatListNicegramPageValues(
                hiddenPeerIds: self.hiddenPeerIds,
                pinnedItems: self.pinnedItems.filter { $0.chat.showInAllFolders },
                widgetHeight: self.widgetHeight
            )
        } else {
            return self
        }
    }
}

public extension ChatListNodeEntry {
    /// Its index names peer 0: no chat to preload or centre a window on, and no chat that "came into the list"
    /// (`ChatListNode.entryPeerIds`, CLN:1565-1568).
    var isNicegramPinnedChat: Bool {
        if case let .PeerEntry(peerEntry) = self, peerEntry.nicegramItem != nil {
            return true
        }
        return false
    }
}

/// CLN:2672-2678.
public func chatListEntriesWithoutHiddenChats(
    _ entries: [ChatListNodeEntry],
    hiddenPeerIds: Set<EnginePeer.Id.Id>
) -> [ChatListNodeEntry] {
    entries.filter { entry in
        if case let .PeerEntry(peerEntry) = entry, hiddenPeerIds.contains(peerEntry.peer.peerId.id) {
            return false
        }
        return true
    }
}
