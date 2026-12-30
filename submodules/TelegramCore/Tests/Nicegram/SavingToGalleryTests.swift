import Postbox
import XCTest
@testable import TelegramCore

final class SavingToGalleryTests: XCTestCase {
    private let chatId = StateSyncFixture.userPeerId(1)
    private let day: Int32 = 24 * 60 * 60
    
    // MARK: - The message
    
    func testAnOrdinaryVideoIsSaved() {
        XCTAssertTrue(self.message().allowsSavingToGallery)
        XCTAssertTrue(self.message(attributes: [self.autoDelete(after: self.day)]).allowsSavingToGallery)
    }
    
    func testAOneTimeVideoIsNotSaved() {
        for timer in [viewOnceTimeout, 3, 10, 30, 60] {
            for openedAt in [nil, 1_000_000] as [Int32?] {
                let timed = AutoclearTimeoutMessageAttribute(timeout: timer, countdownBeginTime: openedAt)
                XCTAssertFalse(self.message(attributes: [timed]).allowsSavingToGallery, "\(timer) s, opened \(String(describing: openedAt))")
                XCTAssertFalse(self.message(attributes: [timed, self.autoDelete(after: self.day)]).allowsSavingToGallery, "\(timer) s in a chat with auto-delete")
            }
        }
    }
    
    func testAProtectedMessageIsNotSaved() {
        XCTAssertFalse(self.message(flags: [.Incoming, .CopyProtected]).allowsSavingToGallery)
        XCTAssertFalse(self.message(from: self.group(flags: .copyProtectionEnabled)).allowsSavingToGallery)
        XCTAssertFalse(self.message(from: self.channel(flags: .copyProtectionEnabled)).allowsSavingToGallery)
        XCTAssertTrue(self.message(from: self.group()).allowsSavingToGallery)
        XCTAssertTrue(self.message(from: self.channel()).allowsSavingToGallery)
    }
    
    func testPaidMediaIsNotSaved() {
        let paid = TelegramMediaPaidContent(amount: 1, extendedMedia: [.full(media: self.video())])
        XCTAssertFalse(self.message(media: [paid]).allowsSavingToGallery)
    }
    
    // MARK: - The chat
    
    func testAPrivateChatForbidsWhenEitherSideDoes() throws {
        XCTAssertTrue(try self.chatAllowsSaving(self.user(), userFlags: []))
        XCTAssertTrue(try self.chatAllowsSaving(self.user(), userFlags: [.premiumRequired]))
        XCTAssertFalse(try self.chatAllowsSaving(self.user(), userFlags: [.copyProtectionEnabled]))
        XCTAssertFalse(try self.chatAllowsSaving(self.user(), userFlags: [.myCopyProtectionEnabled]))
    }
    
    func testAGroupOrAChannelForbids() throws {
        XCTAssertTrue(try self.chatAllowsSaving(self.group()))
        XCTAssertFalse(try self.chatAllowsSaving(self.group(flags: .copyProtectionEnabled)))
        XCTAssertTrue(try self.chatAllowsSaving(self.channel()))
        XCTAssertFalse(try self.chatAllowsSaving(self.channel(flags: .copyProtectionEnabled)))
    }
    
    func testAnOldGroupFollowsItsChannel() throws {
        let old = self.group(channelId: self.channel().id)
        XCTAssertTrue(try self.chatAllowsSaving(old, others: [self.channel()]))
        XCTAssertFalse(try self.chatAllowsSaving(old, others: [self.channel(flags: .copyProtectionEnabled)]))
    }
    
    func testAnUnknownChatDoesNotForbid() throws {
        XCTAssertTrue(try self.chatAllowsSaving(self.user(), isStored: false))
    }
}

private extension SavingToGalleryTests {
    func chatAllowsSaving(_ chat: Peer, others: [Peer] = [], userFlags: CachedUserFlags? = nil, isStored: Bool = true) throws -> Bool {
        let fixture = try StateSyncFixture(name: "gallery")
        defer {
            XCTAssertTrue(fixture.close())
        }
        if isStored {
            fixture.seedPeers([chat] + others)
        }
        let chatId = chat.id
        return try XCTUnwrap(fixture.transaction { transaction in
            if let userFlags {
                transaction.updatePeerCachedData(peerIds: [chatId], update: { _, _ in
                    CachedUserData().withUpdatedFlags(userFlags)
                })
            }
            return transaction.allowsSavingToGallery(fromChat: chatId)
        })
    }
    
    func user() -> TelegramUser {
        return StateSyncFixture.makeUser(id: self.chatId, firstName: "User")
    }
    
    func group(flags: TelegramGroupFlags = [], channelId: PeerId? = nil) -> TelegramGroup {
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
    
    func autoDelete(after timeout: Int32) -> AutoremoveTimeoutMessageAttribute {
        return AutoremoveTimeoutMessageAttribute(timeout: timeout, countdownBeginTime: 1_000_000)
    }
    
    func video() -> TelegramMediaFile {
        return TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.CloudFile, id: 1), partialReference: nil, resource: LocalFileMediaResource(fileId: 1), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "video/mp4", size: nil, attributes: [.Video(duration: 30, size: PixelDimensions(width: 640, height: 360), flags: [], preloadSize: nil, coverTime: nil, videoCodec: nil)], alternativeRepresentations: [])
    }
    
    func message(from chat: Peer? = nil, flags: MessageFlags = [.Incoming], attributes: [MessageAttribute] = [], media: [Media]? = nil) -> Message {
        let chat = chat ?? self.user()
        return Message(stableId: 1, stableVersion: 0, id: MessageId(peerId: chat.id, namespace: Namespaces.Message.Cloud, id: 1), globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: 1_000_000, flags: flags, tags: [], globalTags: [], localTags: [], customTags: [], forwardInfo: nil, author: nil, text: "", attributes: attributes, media: media ?? [self.video()], peers: SimpleDictionary([chat.id: chat]), associatedMessages: SimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
    }
}
