import AccountContext
import ChatListUI
import FeatHiddenChats
import Foundation
import NGCore
import NGUtils
import SwiftSignalKit
import TelegramBridge
import TelegramCore

// Nicegram Assistant Tools (REL-11, tool contract v1.0.0): the host half of the assistant's Telegram tools.
//
// Every function follows the table of the product workspace's
// docs/specs/2026-11-26-ios-release/contracts/device-tools-answer.md (rows 1-18), read at build/736 (f887bdfd).
//
// - Ids are Bot API ids (`EnginePeer.Id.ng_fromInt64` / `ng_toInt64`). Secret chats have none: they are dropped
//   from every read and an id that resolves to one answers `notFound`.
// - Hidden accounts (Double Bottom, `Account.isHidden`) and Nicegram hidden chats (FeatHiddenChats) are left out of
//   every read and answer `notFound` for every act.
// - The account id is the account's own user id in the Bot API form.
// - `send` and `forward` return cloud message ids. Choice: each enqueued message carries a fresh `correlationId`;
//   the adapter waits on `PendingMessageManager.pendingMessageStatus(localId)` (failure reasons) together with
//   `deliveredMessageEvents(peerId:)` (delivery) and reads the cloud id from
//   `synchronouslyLookupCorrelationId`, which PendingMessageManager fills when Telegram accepts the message.
//   No answer within `sendTimeout` throws `.telegram(category: "SEND_TIMEOUT")`; the message is not sent again.
// - No Postbox import and no `.postbox` access (build-system/Make/PostboxImportCheck.py).
// - Reads of history are the local copy only (what the device holds); a chat never opened may answer few messages.
final class TelegramToolHostImpl {
    private let sharedContextProvider: SharedContextProvider
    private let cursors = CursorStore()
    private let sendTimeout: Double = 60

    init(sharedContextProvider: SharedContextProvider) {
        self.sharedContextProvider = sharedContextProvider
    }
}

// MARK: - Reads

extension TelegramToolHostImpl: TelegramToolHost {
    func accounts() async -> [TelegramToolAccount] {
        guard let contexts = try? await visibleContexts() else {
            return []
        }
        var result: [TelegramToolAccount] = []
        for context in contexts {
            let peer = try? await context.engine.data
                .get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
                .awaitForFirstValue()
            guard let peer = peer ?? nil, case let .user(user) = peer else {
                continue
            }
            result.append(TelegramToolAccount(
                firstName: user.firstName ?? "",
                id: context.account.peerId.ng_toInt64(),
                // REL-03 has not listed work accounts yet.
                isWork: false,
                lastName: user.lastName,
                username: peer.addressName
            ))
        }
        return result
    }

    func chat(account: Int64, peerId: Int64) async throws -> TelegramToolChat {
        let context = try await accountContext(account)
        let (id, peer) = try await visiblePeer(peerId, context: context)
        let filters = try await folderFilters(context)
        let isArchived = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.ChatListGroup(id: id))
            .awaitForFirstValue() == .archive
        let index = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.ChatListIndex(id: id))
            .awaitForFirstValue()
        let counters = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.PeerReadCounters(id: id))
            .awaitForFirstValue()
        let isMuted = try await muted(id, context: context)
        let isContact = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Peer.IsContact(id: id))
            .awaitForFirstValue()
        var isPinned = false
        if case let .chatList(chatListIndex) = index {
            isPinned = chatListIndex.pinningIndex != nil
        }
        let facts = MembershipFacts(
            isArchived: isArchived,
            isContact: isContact,
            isMuted: isMuted,
            isUnread: counters.isUnread || counters.count > 0
        )
        return TelegramToolChat(
            folderIds: Self.folderIds(of: peer, facts: facts, filters: filters),
            id: peerId,
            isArchived: isArchived,
            isMuted: isMuted,
            isPinned: isPinned,
            kind: Self.kind(of: peer),
            title: peer.debugDisplayTitle,
            unreadCount: Int(counters.count),
            username: peer.addressName
        )
    }

    func chats(
        account: Int64,
        query: TelegramToolChatQuery
    ) async throws -> TelegramToolPage<TelegramToolChat> {
        let context = try await accountContext(account)
        let filters = try await folderFilters(context)
        let offset = query.cursor.flatMap { Int($0.removing(prefix: "o:")) } ?? 0
        let limit = max(1, min(query.limit, 100))

        let group: EngineChatList.Group = query.filter == .archived ? .archive : .root
        let accountPeerId = context.account.peerId
        // The tail view returns the newest `count` entries; the page skips what earlier pages returned.
        let count = min(offset + limit + 1 + 50, 1000)
        // Typed as the engine's list: Postbox's view types stay unnamed here (PostboxImportCheck.py).
        let list: Signal<EngineChatList, NoError>
        if let folderId = query.folderId {
            guard folderId != 0,
                  let filter = filters.first(where: { $0.id == folderId }),
                  case let .filter(_, _, _, data) = filter
            else {
                throw TelegramToolHostError.notFound
            }
            list = context.account.viewTracker.tailChatListView(
                groupId: group._asGroup(),
                filterPredicate: chatListFilterPredicate(filter: data, accountPeerId: accountPeerId),
                count: count
            )
            |> take(1)
            |> map { view, _ in EngineChatList(view, accountPeerId: accountPeerId) }
        } else {
            list = context.account.viewTracker.tailChatListView(groupId: group._asGroup(), count: count)
            |> take(1)
            |> map { view, _ in EngineChatList(view, accountPeerId: accountPeerId) }
        }
        let items = try await list.awaitForFirstValue().items.sorted { $0.index > $1.index }

        var chats: [TelegramToolChat] = []
        for item in items {
            guard let peer = item.renderedPeer.peer, isVisible(peer) else {
                continue
            }
            let counters = item.readCounters
            let isUnread = (counters?.isUnread ?? false) || (counters?.count ?? 0) > 0
            switch query.filter {
            case .all, .archived:
                break
            case .muted:
                if !item.isMuted { continue }
            case .unmuted:
                if item.isMuted { continue }
            case .unread:
                if !isUnread { continue }
            }
            var isPinned = false
            if case let .chatList(chatListIndex) = item.index {
                isPinned = chatListIndex.pinningIndex != nil
            }
            let facts = MembershipFacts(
                isArchived: group == .archive,
                isContact: item.isContact,
                isMuted: item.isMuted,
                isUnread: isUnread
            )
            chats.append(TelegramToolChat(
                folderIds: Self.folderIds(of: peer, facts: facts, filters: filters),
                id: peer.id.ng_toInt64(),
                isArchived: group == .archive,
                isMuted: item.isMuted,
                isPinned: isPinned,
                kind: Self.kind(of: peer),
                title: peer.debugDisplayTitle,
                unreadCount: Int(counters?.count ?? 0),
                username: peer.addressName
            ))
        }
        let page = Array(chats.dropFirst(offset).prefix(limit))
        let hasMore = chats.count > offset + limit
        return TelegramToolPage(items: page, nextCursor: hasMore ? "o:\(offset + limit)" : nil)
    }

    func folders(account: Int64) async throws -> [TelegramToolFolder] {
        let context = try await accountContext(account)
        return try await folderFilters(context).compactMap { filter in
            guard case let .filter(id, title, _, data) = filter else {
                return nil
            }
            return TelegramToolFolder(id: id, isShared: data.isShared, title: title.text)
        }
    }

    func messages(
        account: Int64,
        query: TelegramToolHistoryQuery
    ) async throws -> TelegramToolPage<TelegramToolMessage> {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(query.peerId, context: context)
        let namespace = Namespaces.Message.Cloud
        let before = query.cursor.flatMap { Int32($0.removing(prefix: "b:")) } ?? query.beforeMessageId
        let limit = max(1, min(query.limit, 100))

        var from: EngineMessage.Index = .upperBound(peerId: id, namespace: namespace)
        if let before {
            let anchor = try await context.engine.data
                .get(TelegramEngine.EngineData.Item.Messages.Message(
                    id: EngineMessage.Id(peerId: id, namespace: namespace, id: before)
                ))
                .awaitForFirstValue()
            guard let anchor else {
                return TelegramToolPage(items: [], nextCursor: nil)
            }
            from = anchor.index
        }
        let messages = try await TelegramRawPostbox
            .messages(
                peerId: id,
                namespace: namespace,
                from: from,
                to: .lowerBound(peerId: id, namespace: namespace),
                limit: limit + 1,
                engine: context.engine
            )
            .awaitForFirstValue()
            .sorted { $0.index > $1.index }
        let page = Array(messages.prefix(limit))
        let next = messages.count > limit ? page.last.map { "b:\($0.id.id)" } : nil
        return TelegramToolPage(items: page.map(Self.toolMessage), nextCursor: next)
    }

    func searchContacts(
        account: Int64,
        limit: Int,
        query: String
    ) async throws -> [TelegramToolChat] {
        let context = try await accountContext(account)
        let (peers, _) = try await context.engine.contacts
            .searchContacts(query: query)
            .awaitForFirstValue()
        var result: [TelegramToolChat] = []
        for peer in peers where isVisible(peer) {
            if result.count >= max(1, min(limit, 50)) {
                break
            }
            if let chat = try? await chat(account: account, peerId: peer.id.ng_toInt64()) {
                result.append(chat)
            }
        }
        return result
    }

    func searchMessages(
        account: Int64,
        query: TelegramToolSearchQuery
    ) async throws -> TelegramToolPage<TelegramToolMessage> {
        let context = try await accountContext(account)
        let location: SearchMessagesLocation
        if let peerId = query.peerId {
            let (id, _) = try await visiblePeer(peerId, context: context)
            location = .peer(peerId: id, fromId: nil, tags: nil, reactions: nil, threadId: nil, minDate: nil, maxDate: nil)
        } else {
            location = .general(scope: .everywhere, groupId: nil, tags: nil, minDate: nil, maxDate: nil, folderId: nil, communityId: nil)
        }
        let limit = max(1, min(query.limit, 100))
        // The cursor names a device-held `SearchMessagesState` and how many results earlier pages returned.
        let previous = query.cursor.flatMap { cursors.search($0) }
        let (result, state) = try await (context.engine.messages
            .searchMessages(location: location, query: query.text, state: previous?.state, limit: Int32(limit))
            |> take(1))
            .awaitForFirstValue()
        let visible = result.messages
            .map(EngineMessage.init)
            .filter { message in
                message.id.peerId.namespace != Namespaces.Peer.SecretChat && !isHiddenChat(message.id.peerId)
            }
        let skipped = previous?.returned ?? 0
        let page = Array(visible.dropFirst(skipped).prefix(limit))
        var nextCursor: String?
        if !result.completed || visible.count > skipped + limit {
            nextCursor = cursors.store(state: state, returned: skipped + page.count)
        }
        return TelegramToolPage(items: page.map(Self.toolMessage), nextCursor: nextCursor)
    }

    func recipient(account: Int64, peerId: Int64) async throws -> TelegramToolRecipient {
        let context = try await accountContext(account)
        let (id, peer) = try await visiblePeer(peerId, context: context)
        // «New recipient»: the chat is not in the chat list, so no message was ever exchanged on this device.
        let index = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.ChatListIndex(id: id))
            .awaitForFirstValue()
        return TelegramToolRecipient(
            isNew: index == nil,
            kind: Self.kind(of: peer),
            title: peer.debugDisplayTitle,
            username: peer.addressName
        )
    }

    func messagesById(
        account: Int64,
        ids: [Int32],
        peerId: Int64
    ) async throws -> [TelegramToolMessage] {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        let messageIds = Set(ids.map { EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: $0) })
        let messages = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.Messages(ids: messageIds))
            .awaitForFirstValue()
        return ids.compactMap { messageId in
            messages[EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: messageId)]
                .map(Self.toolMessage)
        }
    }
}

// MARK: - Acts

extension TelegramToolHostImpl {
    func archive(
        account: Int64,
        archived: Bool,
        peerId: Int64
    ) async throws {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        try await context.engine.peers
            .updatePeersGroupIdInteractively(peerIds: [id], groupId: archived ? .archive : .root)
            .awaitForCompletion()
    }

    func deleteForEveryone(
        account: Int64,
        ids: [Int32],
        peerId: Int64
    ) async throws {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        let messageIds = ids.map { EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: $0) }
        try await context.engine.messages
            .deleteMessagesInteractively(messageIds: messageIds, type: .forEveryone)
            .awaitForCompletion()
    }

    func forward(
        account: Int64,
        fromPeerId: Int64,
        ids: [Int32],
        toPeerId: Int64
    ) async throws -> [Int32] {
        let context = try await accountContext(account)
        let (sourceId, _) = try await visiblePeer(fromPeerId, context: context)
        let (destinationId, _) = try await visiblePeer(toPeerId, context: context)
        let sourceIds = ids.map { EngineMessage.Id(peerId: sourceId, namespace: Namespaces.Message.Cloud, id: $0) }
        let sources = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.Messages(ids: Set(sourceIds)))
            .awaitForFirstValue()
        guard sources.count == sourceIds.count else {
            throw TelegramToolHostError.notFound
        }
        if sources.values.contains(where: { $0._asMessage().isCopyProtected() }) {
            throw TelegramToolHostError.forwardsRestricted
        }
        let correlationIds = sourceIds.map { _ in Int64.random(in: 1 ... Int64.max) }
        let messages = zip(sourceIds, correlationIds).map { source, correlationId in
            EnqueueMessage.forward(
                source: source,
                threadId: nil,
                grouping: .auto,
                attributes: [],
                correlationId: correlationId
            )
        }
        let localIds = try await enqueueMessages(account: context.account, peerId: destinationId, messages: messages)
            .awaitForFirstValue()
        var sent: [Int32] = []
        for (localId, correlationId) in zip(localIds, correlationIds) {
            guard let localId else {
                throw TelegramToolHostError.telegram(category: "FORWARD_FAILED")
            }
            sent.append(try await cloudId(localId: localId, correlationId: correlationId, context: context))
        }
        return sent
    }

    func markRead(account: Int64, peerId: Int64) async throws {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        try await context.engine.messages
            .togglePeersUnreadMarkInteractively(peerIds: [id], setToValue: false)
            .awaitForCompletion()
    }

    func setMute(
        account: Int64,
        peerId: Int64,
        state: TelegramToolMuteState
    ) async throws -> TelegramToolMuteState {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        let settings = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: id))
            .awaitForFirstValue()
        let previous = Self.toolMuteState(settings.muteState)

        // `muteInterval`: nil = default, 0 = unmuted, Int32.max = muted until unmuted, else seconds from now
        // (ChangePeerNotificationSettings.swift:189-203).
        let muteInterval: Int32?
        switch state {
        case .default:
            muteInterval = nil
        case .unmuted:
            muteInterval = 0
        case let .muted(until):
            if let until {
                let seconds = until.timeIntervalSinceNow
                muteInterval = seconds <= 0 ? 0 : Int32(min(seconds.rounded(.up), Double(Int32.max - 1)))
            } else {
                muteInterval = Int32.max
            }
        }
        try await context.engine.peers
            .updatePeerMuteSetting(peerId: id, threadId: nil, muteInterval: muteInterval)
            .awaitForCompletion()
        return previous
    }

    func setPinned(
        account: Int64,
        messageId: Int32,
        peerId: Int64,
        pinned: Bool,
        silent: Bool
    ) async throws {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(peerId, context: context)
        let message = EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: messageId)
        let update: PinnedMessageUpdate = pinned
            ? .pin(id: message, silent: silent, forThisPeerOnlyIfPossible: false)
            : .clear(id: message)
        do {
            try await context.engine.messages
                .requestUpdatePinnedMessage(peerId: id, update: update)
                .awaitForCompletion()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // UpdatePinnedMessageError has only `.generic`.
            throw TelegramToolHostError.telegram(category: "UPDATE_PINNED_MESSAGE_FAILED")
        }
    }

    func send(
        account: Int64,
        message: TelegramToolOutgoingMessage
    ) async throws -> Int32 {
        let context = try await accountContext(account)
        let (id, _) = try await visiblePeer(message.peerId, context: context)
        var attributes: [EngineMessage.Attribute] = []
        if message.silent {
            attributes.append(NotificationInfoMessageAttribute(flags: .muted))
        }
        let correlationId = Int64.random(in: 1 ... Int64.max)
        let enqueued = EnqueueMessage.message(
            text: message.text,
            attributes: attributes,
            inlineStickers: [:],
            mediaReference: nil,
            threadId: nil,
            replyToMessageId: message.replyTo.map {
                EngineMessageReplySubject(
                    messageId: EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: $0),
                    quote: nil,
                    innerSubject: nil
                )
            },
            replyToStoryId: nil,
            localGroupingKey: nil,
            correlationId: correlationId,
            bubbleUpEmojiOrStickersets: []
        )
        let localIds = try await enqueueMessages(account: context.account, peerId: id, messages: [enqueued])
            .awaitForFirstValue()
        guard let localId = localIds.first ?? nil else {
            throw TelegramToolHostError.telegram(category: "SEND_FAILED")
        }
        return try await cloudId(localId: localId, correlationId: correlationId, context: context)
    }

    func updateFolder(
        account: Int64,
        change: TelegramToolFolderChange
    ) async throws -> TelegramToolFolderChangeResult {
        let context = try await accountContext(account)
        let (id, peer) = try await visiblePeer(change.peerId, context: context)
        guard change.folderId != 0 else {
            throw TelegramToolHostError.notFound
        }
        let filters = try await folderFilters(context)
        guard let filter = filters.first(where: { $0.id == change.folderId }),
              case let .filter(_, _, _, currentData) = filter
        else {
            throw TelegramToolHostError.notFound
        }
        if currentData.isShared {
            throw TelegramToolHostError.sharedFolder
        }
        // Category rules decide membership too (rows 16-17): read the facts before the change.
        let isArchived = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.ChatListGroup(id: id))
            .awaitForFirstValue() == .archive
        let counters = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Messages.PeerReadCounters(id: id))
            .awaitForFirstValue()
        let isContact = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Peer.IsContact(id: id))
            .awaitForFirstValue()
        let isMuted = try await muted(id, context: context)
        let facts = MembershipFacts(
            isArchived: isArchived,
            isContact: isContact,
            isMuted: isMuted,
            isUnread: counters.isUnread || counters.count > 0
        )

        let outcome = Locked<TelegramToolFolderChangeResult>(.none)
        let folderId = change.folderId
        let action = change.action
        _ = try await context.engine.peers
            .updateChatListFiltersInteractively { filters in
                filters.map { filter in
                    guard case .filter(folderId, let title, let emoticon, var data) = filter else {
                        return filter
                    }
                    let result = Self.apply(action, peerId: id, peer: peer, facts: facts, data: &data)
                    outcome.set(result)
                    return .filter(id: folderId, title: title, emoticon: emoticon, data: data)
                }
            }
            .awaitForFirstValue()
        return outcome.get()
    }
}

// MARK: - Folder rules (device-tools-answer rows 16-17)

private extension TelegramToolHostImpl {
    struct MembershipFacts {
        let isArchived: Bool
        let isContact: Bool
        let isMuted: Bool
        let isUnread: Bool
    }

    /// Whether a folder's category rules alone include the chat (explicit lists are read separately). A close reading
    /// of `ChatListFilterPredicate.includes` from the facts the engine gives without Postbox.
    static func includedByRules(_ peer: EnginePeer, facts: MembershipFacts, data: ChatListFilterData) -> Bool {
        if data.excludeArchived && facts.isArchived { return false }
        if data.excludeMuted && facts.isMuted { return false }
        if data.excludeRead && !facts.isUnread { return false }
        switch kind(of: peer) {
        case .bot:
            return data.categories.contains(.bots)
        case .channel:
            return data.categories.contains(.channels)
        case .group:
            return data.categories.contains(.groups)
        case .user:
            return data.categories.contains(facts.isContact ? .contacts : .nonContacts)
        }
    }

    static func isMember(_ peer: EnginePeer, facts: MembershipFacts, data: ChatListFilterData) -> Bool {
        if data.excludePeers.contains(peer.id) { return false }
        if data.includePeers.peers.contains(peer.id) || data.includePeers.pinnedPeers.contains(peer.id) { return true }
        return includedByRules(peer, facts: facts, data: data)
    }

    static func folderIds(of peer: EnginePeer, facts: MembershipFacts, filters: [ChatListFilter]) -> [Int32] {
        filters.compactMap { filter in
            guard case let .filter(id, _, _, data) = filter else { return nil }
            return isMember(peer, facts: facts, data: data) ? id : nil
        }
    }

    static func apply(
        _ action: TelegramToolFolderChange.Action,
        peerId: EnginePeer.Id,
        peer: EnginePeer,
        facts: MembershipFacts,
        data: inout ChatListFilterData
    ) -> TelegramToolFolderChangeResult {
        switch action {
        case .add:
            if let index = data.excludePeers.firstIndex(of: peerId) {
                data.excludePeers.remove(at: index)
                return .removedFromExcluded
            }
            if isMember(peer, facts: facts, data: data) {
                // Already in the folder, by the list or by a category rule: undo of a no-op is a no-op.
                return .none
            }
            return data.includePeers.addPeer(peerId) ? .addedToIncluded : .none
        case .remove:
            if data.includePeers.removePeer(peerId) {
                return .removedFromIncluded
            }
            if !data.excludePeers.contains(peerId) && includedByRules(peer, facts: facts, data: data) {
                data.excludePeers.append(peerId)
                return .addedToExcluded
            }
            return .none
        case let .revert(previous):
            switch previous {
            case .none:
                return .none
            case .addedToIncluded:
                return data.includePeers.removePeer(peerId) ? .removedFromIncluded : .none
            case .removedFromIncluded:
                return data.includePeers.addPeer(peerId) ? .addedToIncluded : .none
            case .addedToExcluded:
                guard let index = data.excludePeers.firstIndex(of: peerId) else { return .none }
                data.excludePeers.remove(at: index)
                return .removedFromExcluded
            case .removedFromExcluded:
                guard !data.excludePeers.contains(peerId) else { return .none }
                data.excludePeers.append(peerId)
                return .addedToExcluded
            }
        }
    }
}

// MARK: - Accounts, peers, visibility

private extension TelegramToolHostImpl {
    func visibleContexts() async throws -> [AccountContext] {
        let sharedContext = try await sharedContextProvider.sharedContext()
        let active = try await sharedContext.activeAccountContexts.awaitForFirstValue()
        return active.accounts
            .map { $0.1 }
            .filter { !$0.account.isHidden }
    }

    func accountContext(_ account: Int64) async throws -> AccountContext {
        let contexts = try await visibleContexts()
        guard let context = contexts.first(where: { $0.account.peerId.ng_toInt64() == account }) else {
            throw TelegramToolHostError.notFound
        }
        return context
    }

    /// The peer behind a Bot API id, or `notFound` for an unknown, secret or hidden chat.
    func visiblePeer(_ botApiId: Int64, context: AccountContext) async throws -> (EnginePeer.Id, EnginePeer) {
        let id = EnginePeer.Id.ng_fromInt64(botApiId)
        let peer = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Peer.Peer(id: id))
            .awaitForFirstValue()
        guard let peer, isVisible(peer) else {
            throw TelegramToolHostError.notFound
        }
        return (id, peer)
    }

    func isVisible(_ peer: EnginePeer) -> Bool {
        if case .secretChat = peer { return false }
        if peer.id.namespace == Namespaces.Peer.SecretChat { return false }
        return !isHiddenChat(peer.id)
    }

    /// Nicegram hidden chats are keyed by the peer id's internal value (ChatContextMenus.swift, ChatListNode.swift).
    func isHiddenChat(_ id: EnginePeer.Id) -> Bool {
        HiddenChatsContainer.shared.getChatStatusUseCase()
            .isChatHidden(peerId: id.id._internalGetInt64Value())
    }

    func folderFilters(_ context: AccountContext) async throws -> [ChatListFilter] {
        try await context.engine.peers.updatedChatListFilters()
            .awaitForFirstValue()
            .filter { if case .filter = $0 { return true } else { return false } }
    }

    func muted(_ id: EnginePeer.Id, context: AccountContext) async throws -> Bool {
        let settings = try await context.engine.data
            .get(TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: id))
            .awaitForFirstValue()
        if case let .muted(until) = settings.muteState {
            return until > Int32(Date().timeIntervalSince1970)
        }
        return false
    }

    /// Waits until Telegram accepts the message and returns its cloud id.
    func cloudId(localId: EngineMessage.Id, correlationId: Int64, context: AccountContext) async throws -> Int32 {
        let manager = context.account.pendingMessageManager!
        enum Outcome {
            case delivered(Int32)
            case failed(PendingMessageFailureReason)
            case timedOut
        }
        let status = manager.pendingMessageStatus(localId)
        let delivered = manager.deliveredMessageEvents(peerId: localId.peerId) |> map { _ in Void() }
        let outcome = combineLatest(status, (nil, nil), delivered, Void())
            |> map { statusAndError, _ -> Outcome? in
                if let reason = statusAndError.1 {
                    return .failed(reason)
                }
                if let cloud = manager.synchronouslyLookupCorrelationId(correlationId: correlationId) {
                    return .delivered(cloud.id)
                }
                return nil
            }
            |> filter { $0 != nil }
            |> map { $0! }
            |> take(1)
            |> timeout(sendTimeout, queue: Queue.concurrentDefaultQueue(), alternate: .single(.timedOut))
        switch try await outcome.awaitForFirstValue() {
        case let .delivered(id):
            return id
        case let .failed(reason):
            throw Self.error(reason)
        case .timedOut:
            throw TelegramToolHostError.telegram(category: "SEND_TIMEOUT")
        }
    }
}

// MARK: - Mapping

private extension TelegramToolHostImpl {
    static func kind(of peer: EnginePeer) -> TelegramToolChat.Kind {
        switch peer {
        case let .user(user):
            return user.botInfo != nil ? .bot : .user
        case let .channel(channel):
            if case .broadcast = channel.info {
                return .channel
            }
            return .group
        default:
            return .group
        }
    }

    static func toolMessage(_ message: EngineMessage) -> TelegramToolMessage {
        TelegramToolMessage(
            attachmentKinds: message.media.map(attachmentKind),
            authorId: message.author?.id.ng_toInt64(),
            authorIsSelf: !message.flags.contains(.Incoming),
            authorName: message.author?.debugDisplayTitle,
            date: Date(timeIntervalSince1970: TimeInterval(message.timestamp)),
            id: message.id.id,
            peerId: message.id.peerId.ng_toInt64(),
            text: message.text
        )
    }

    static func attachmentKind(_ media: EngineRawMedia) -> String {
        switch media {
        case is TelegramMediaImage:
            return "photo"
        case let file as TelegramMediaFile:
            if file.isInstantVideo { return "video_note" }
            if file.isVideo { return "video" }
            if file.isVoice { return "voice" }
            if file.isMusic { return "audio" }
            if file.isSticker || file.isAnimated { return "sticker" }
            return "file"
        case is TelegramMediaWebpage:
            return "link"
        case is TelegramMediaPoll:
            return "poll"
        case is TelegramMediaMap:
            return "location"
        case is TelegramMediaContact:
            return "contact"
        default:
            return "other"
        }
    }

    static func toolMuteState(_ state: EnginePeer.NotificationSettings.MuteState) -> TelegramToolMuteState {
        switch state {
        case .default:
            return .default
        case .unmuted:
            return .unmuted
        case let .muted(until):
            if until >= Int32.max - 1 {
                return .muted(until: nil)
            }
            return .muted(until: Date(timeIntervalSince1970: TimeInterval(until)))
        }
    }

    static func error(_ reason: PendingMessageFailureReason) -> TelegramToolHostError {
        switch reason {
        case .flood:
            // PendingMessageManager drops the wait length; the caller never retries anyway.
            return .floodWait(seconds: 0)
        case .publicBan:
            return .telegram(category: "PEER_FLOOD")
        case .mediaRestricted:
            return .telegram(category: "CHAT_SEND_MEDIA_FORBIDDEN")
        case .slowmodeActive:
            return .telegram(category: "SLOWMODE_WAIT")
        case .tooMuchScheduled:
            return .telegram(category: "SCHEDULE_TOO_MUCH")
        case .voiceMessagesForbidden:
            return .telegram(category: "VOICE_MESSAGES_FORBIDDEN")
        case .sendingTooFast:
            return .telegram(category: "SENDING_TOO_FAST")
        case .nonPremiumMessagesForbidden:
            return .telegram(category: "PRIVACY_PREMIUM_REQUIRED")
        case .starsBalanceTooLow:
            // Telegram 13.5: a paid message with too few Stars (server BALANCE_TOO_LOW).
            return .telegram(category: "BALANCE_TOO_LOW")
        }
    }
}

// MARK: - Cursors

/// Search cursors point at device-held `SearchMessagesState` values, which cannot be serialized.
private final class CursorStore {
    struct Search {
        let state: SearchMessagesState
        let returned: Int
    }

    private let lock = NSLock()
    private var searches: [String: Search] = [:]
    private var order: [String] = []

    func store(state: SearchMessagesState, returned: Int) -> String {
        let key = "s:" + UUID().uuidString.lowercased()
        lock.lock()
        defer { lock.unlock() }
        searches[key] = Search(state: state, returned: returned)
        order.append(key)
        if order.count > 32 {
            searches.removeValue(forKey: order.removeFirst())
        }
        return key
    }

    func search(_ key: String) -> Search? {
        lock.lock()
        defer { lock.unlock() }
        return searches[key]
    }
}
