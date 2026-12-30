import Postbox
import XCTest
@testable import TelegramCore

final class SavingToGalleryTests: XCTestCase {
    private let userId = StateSyncFixture.userPeerId(1)
    private let day: Int32 = 24 * 60 * 60
    
    // MARK: - The message
    
    func testAnOrdinaryVideoIsSaved() {
        XCTAssertTrue(self.message().allowsSavingToGallery)
        XCTAssertTrue(self.message(attributes: [self.chatTimer(self.day)]).allowsSavingToGallery)
        XCTAssertTrue(self.message(from: self.secretChat()).allowsSavingToGallery)
    }
    
    func testAOneTimeVideoIsNotSaved() {
        for timer in [viewOnceTimeout, 3, 10, 30, 60] {
            for openedAt in [nil, 1_000_000] as [Int32?] {
                let timed = AutoclearTimeoutMessageAttribute(
                    timeout: timer,
                    countdownBeginTime: openedAt
                )
                XCTAssertFalse(self.message(attributes: [timed]).allowsSavingToGallery, "\(timer) s, opened \(String(describing: openedAt))")
                XCTAssertFalse(self.message(attributes: [timed, self.chatTimer(self.day)]).allowsSavingToGallery, "\(timer) s in a chat with auto-delete")
            }
        }
    }
    
    // A secret chat keeps the timer of a video in the attribute of auto-delete.
    func testATimedVideoOfASecretChatIsNotSaved() {
        for timer in [viewOnceTimeout, 1, 30, 60] {
            let message = self.message(
                from: self.secretChat(),
                attributes: [self.chatTimer(timer)]
            )
            XCTAssertFalse(message.allowsSavingToGallery, "\(timer) s")
        }
    }
    
    func testATimedVideoSentAsAFileIsNotSaved() {
        let message = self.message(
            attributes: [self.chatTimer(30)],
            media: [self.video(attributes: [.FileName(fileName: "video.mp4")])]
        )
        XCTAssertFalse(message.allowsSavingToGallery)
    }
    
    func testAProtectedMessageIsNotSaved() {
        XCTAssertFalse(self.message(flags: [.Incoming, .CopyProtected]).allowsSavingToGallery)
        XCTAssertFalse(self.message(from: self.group(flags: .copyProtectionEnabled)).allowsSavingToGallery)
        XCTAssertFalse(self.message(from: self.channel(flags: .copyProtectionEnabled)).allowsSavingToGallery)
        XCTAssertTrue(self.message(from: self.group()).allowsSavingToGallery)
        XCTAssertTrue(self.message(from: self.channel()).allowsSavingToGallery)
    }
    
    func testPaidMediaIsNotSaved() {
        let paid = TelegramMediaPaidContent(
            amount: 1,
            extendedMedia: [.full(media: self.video())]
        )
        XCTAssertFalse(self.message(media: [paid]).allowsSavingToGallery)
    }
    
    // MARK: - The chat
    
    func testAPrivateChatForbidsWhenEitherSideDoes() throws {
        try self.checkBothSides(of: self.user())
    }
    
    func testASecretChatForbidsWhenEitherSideDoes() throws {
        try self.checkBothSides(of: self.secretChat())
    }
    
    func testAGroupOrAChannelForbids() throws {
        XCTAssertTrue(try self.allowsSaving(from: self.group()))
        XCTAssertFalse(try self.allowsSaving(from: self.group(flags: .copyProtectionEnabled)))
        XCTAssertTrue(try self.allowsSaving(from: self.channel()))
        XCTAssertFalse(try self.allowsSaving(from: self.channel(flags: .copyProtectionEnabled)))
    }
    
    func testAnOldGroupFollowsItsChannel() throws {
        let old = self.group(channelId: self.channel().id)
        let open = try self.allowsSaving(
            from: old,
            others: [self.channel()]
        )
        let protected = try self.allowsSaving(
            from: old,
            others: [self.channel(flags: .copyProtectionEnabled)]
        )
        XCTAssertTrue(open)
        XCTAssertFalse(protected)
    }
    
    func testAChatThatIsNotLoadedDoesNotForbid() throws {
        XCTAssertTrue(try self.allowsSaving(from: self.user()))
        XCTAssertTrue(try self.allowsSaving(from: nil))
    }
    
    // MARK: - Telegram's auto-save
    
    func testAutoSaveKeepsAnOrdinaryVideo() throws {
        for chat in [self.user(), self.group(), self.channel()] as [Peer] {
            XCTAssertTrue(try self.allowsAutoSaving(of: self.message(from: chat)), "\(chat.id)")
        }
    }
    
    func testAutoSaveAsksTheChat() throws {
        for flags in [.copyProtectionEnabled, .myCopyProtectionEnabled] as [CachedUserFlags] {
            let isAllowed = try self.allowsAutoSaving(
                of: self.message(),
                userFlags: flags
            )
            XCTAssertFalse(isAllowed, "\(flags)")
        }
        // The message is not stored: only the chat can refuse.
        for chat in [self.group(flags: .copyProtectionEnabled), self.channel(flags: .copyProtectionEnabled)] as [Peer] {
            let isAllowed = try self.allowsAutoSaving(
                of: self.message(from: chat),
                isStored: false
            )
            XCTAssertFalse(isAllowed, "\(chat.id)")
        }
    }
    
    func testAutoSaveAsksTheMessage() throws {
        let protected = self.message(flags: [.Incoming, .CopyProtected])
        XCTAssertFalse(try self.allowsAutoSaving(of: protected))
        let timed = self.message(attributes: [AutoclearTimeoutMessageAttribute(timeout: 30, countdownBeginTime: nil)])
        XCTAssertFalse(try self.allowsAutoSaving(of: timed))
    }
}

private extension SavingToGalleryTests {
    func checkBothSides(of chat: Peer) throws {
        let cases: [(CachedUserFlags, Bool)] = [
            ([], true),
            ([.premiumRequired], true),
            ([.copyProtectionEnabled], false),
            ([.myCopyProtectionEnabled], false)
        ]
        for (flags, isAllowed) in cases {
            let result = try self.allowsSaving(
                from: chat,
                userFlags: flags
            )
            XCTAssertEqual(result, isAllowed, "\(flags)")
        }
    }
    
    func allowsSaving(
        from chat: Peer?,
        others: [Peer] = [],
        userFlags: CachedUserFlags? = nil
    ) throws -> Bool {
        let fixture = try StateSyncFixture(name: "gallery")
        defer {
            XCTAssertTrue(fixture.close())
        }
        fixture.seedPeers([chat].compactMap { $0 } + others)
        let userId = self.userId
        let chatId = chat?.id ?? userId
        return try XCTUnwrap(fixture.transaction { transaction in
            if let userFlags {
                transaction.updatePeerCachedData(peerIds: [userId], update: { _, _ in
                    CachedUserData().withUpdatedFlags(userFlags)
                })
            }
            return transaction.allowsSavingToGallery(fromChat: chatId)
        })
    }
    
    func allowsAutoSaving(
        of message: Message,
        isStored: Bool = true,
        userFlags: CachedUserFlags = []
    ) throws -> Bool {
        let fixture = try StateSyncFixture(name: "auto-save")
        defer {
            XCTAssertTrue(fixture.close())
        }
        let chatId = message.id.peerId
        fixture.seedPeers([try XCTUnwrap(message.peers[chatId])])
        let media = AnyMediaReference.message(
            message: MessageReference(message),
            media: try XCTUnwrap(message.media.first)
        )
        let userId = self.userId
        return try XCTUnwrap(fixture.transaction { transaction in
            transaction.updatePeerCachedData(peerIds: [userId], update: { _, _ in
                CachedUserData().withUpdatedFlags(userFlags)
            })
            if isStored {
                let _ = transaction.addMessages([self.stored(message)], location: .UpperHistoryBlock)
            }
            return transaction.allowsSavingToGallery(
                media,
                fromChat: chatId
            )
        })
    }
    
    func stored(_ message: Message) -> StoreMessage {
        return StoreMessage(
            id: message.id,
            customStableId: nil,
            globallyUniqueId: nil,
            groupingKey: nil,
            threadId: nil,
            timestamp: message.timestamp,
            flags: StoreMessageFlags(message.flags),
            tags: [],
            globalTags: [],
            localTags: [],
            forwardInfo: nil,
            authorId: nil,
            text: message.text,
            attributes: message.attributes,
            media: []
        )
    }
    
    func user() -> TelegramUser {
        return StateSyncFixture.makeUser(
            id: self.userId,
            accessHash: 1,
            firstName: "User"
        )
    }
    
    func secretChat() -> TelegramSecretChat {
        return TelegramSecretChat(
            id: PeerId(namespace: Namespaces.Peer.SecretChat, id: PeerId.Id._internalFromInt64Value(4)),
            creationDate: 0,
            regularPeerId: self.userId,
            accessHash: 1,
            role: .creator,
            embeddedState: .active,
            messageAutoremoveTimeout: nil
        )
    }
    
    func group(
        flags: TelegramGroupFlags = [],
        channelId: PeerId? = nil
    ) -> TelegramGroup {
        return TelegramGroup(
            id: PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(2)),
            title: "Group",
            photo: [],
            participantCount: 2,
            role: .member,
            membership: .Member,
            flags: flags,
            defaultBannedRights: nil,
            migrationReference: channelId.map { TelegramGroupToChannelMigrationReference(peerId: $0, accessHash: 1) },
            creationDate: 0,
            version: 0
        )
    }
    
    func channel(flags: TelegramChannelFlags = []) -> TelegramChannel {
        return StateSyncFixture.makeChannel(
            id: StateSyncFixture.channelPeerId(3),
            accessHash: 1,
            title: "Channel"
        ).withUpdatedFlags(flags)
    }
    
    /// The timer of the whole chat, and in a secret chat also the timer of a video.
    func chatTimer(_ timeout: Int32) -> AutoremoveTimeoutMessageAttribute {
        return AutoremoveTimeoutMessageAttribute(
            timeout: timeout,
            countdownBeginTime: nil
        )
    }
    
    func video(attributes: [TelegramMediaFileAttribute]? = nil) -> TelegramMediaFile {
        let video = TelegramMediaFileAttribute.Video(
            duration: 30,
            size: PixelDimensions(width: 640, height: 360),
            flags: [],
            preloadSize: nil,
            coverTime: nil,
            videoCodec: nil
        )
        return TelegramMediaFile(
            fileId: MediaId(namespace: Namespaces.Media.CloudFile, id: 1),
            partialReference: nil,
            resource: LocalFileMediaResource(fileId: 1),
            previewRepresentations: [],
            videoThumbnails: [],
            immediateThumbnailData: nil,
            mimeType: "video/mp4",
            size: nil,
            attributes: attributes ?? [video],
            alternativeRepresentations: []
        )
    }
    
    func message(
        from chat: Peer? = nil,
        flags: MessageFlags = [.Incoming],
        attributes: [MessageAttribute] = [],
        media: [Media]? = nil
    ) -> Message {
        let chat = chat ?? self.user()
        return Message(
            stableId: 1,
            stableVersion: 0,
            id: MessageId(peerId: chat.id, namespace: Namespaces.Message.Cloud, id: 1),
            globallyUniqueId: nil,
            groupingKey: nil,
            groupInfo: nil,
            threadId: nil,
            timestamp: 1_000_000,
            flags: flags,
            tags: [],
            globalTags: [],
            localTags: [],
            customTags: [],
            forwardInfo: nil,
            author: nil,
            text: "",
            attributes: attributes,
            media: media ?? [self.video()],
            peers: SimpleDictionary([chat.id: chat]),
            associatedMessages: SimpleDictionary(),
            associatedMessageIds: [],
            associatedMedia: [:],
            associatedThreadInfo: nil,
            associatedStories: [:]
        )
    }
}
