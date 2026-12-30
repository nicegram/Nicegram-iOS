import Foundation
import Postbox
import SwiftSignalKit
import XCTest
@testable import TelegramCore

/// The real upload queue over a real Postbox. The server refuses the stories.
final class StoryNotPublishedTests: StateSyncTestCase {
    private let sendStory = "stories.sendStory"
    
    private var pendingStoryManager: PendingStoryManager?
    
    override func tearDown() {
        self.pendingStoryManager = nil
        // The queue works on the main thread, and closing the fixture blocks it.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        super.tearDown()
    }
    
    func testARefusedStoryStaysInTheQueueWithItsReason() {
        self.server.on(self.sendStory, .error(code: 400, text: "STORIES_TOO_MUCH"))
        self.launch(with: [1])
        
        self.waitForReason(.dailyLimit, stableId: 1)
        XCTAssertEqual(self.queuedIds(), [1])
    }
    
    func testTheRestOfTheQueueGoesOn() {
        self.server.on(self.sendStory, .error(code: 400, text: "STORIES_TOO_MUCH"))
        self.server.on(self.sendStory, .error(code: 400, text: "MEDIA_FILE_INVALID"))
        self.launch(with: [1, 2])
        
        self.waitForReason(.other(errorCode: "MEDIA_FILE_INVALID"), stableId: 2)
        XCTAssertEqual(self.localState().notPublishedReason(stableId: 1), .dailyLimit)
        XCTAssertEqual(self.queuedIds(), [1, 2])
    }
    
    func testTheStoryIsSentAgainOnlyWhenThePersonAsks() {
        self.server.on(self.sendStory, .error(code: 400, text: "STORIES_TOO_MUCH"))
        self.launch(with: [1])
        self.waitForReason(.dailyLimit, stableId: 1)
        XCTAssertEqual(self.sentStoryCount(), 1)
        
        self.server.on(self.sendStory, .error(code: 400, text: "STORY_SEND_FLOOD_WEEKLY_100"))
        self.updateLocalState { $0.publishAgain(stableId: 1) }
        
        self.waitForReason(.weeklyLimit, stableId: 1)
        XCTAssertEqual(self.sentStoryCount(), 2)
    }
    
    func testARelaunchDoesNotSendARefusedStory() {
        self.server.on(self.sendStory, .error(code: 400, text: "MEDIA_FILE_INVALID"))
        self.launch(with: [1, 2]) { state in
            state.keepAsNotPublished(stableId: 1, errorCode: "STORIES_TOO_MUCH")
        }
        
        self.waitForReason(.other(errorCode: "MEDIA_FILE_INVALID"), stableId: 2)
        XCTAssertEqual(self.sentStoryCount(), 1)
        XCTAssertEqual(self.localState().notPublishedReason(stableId: 1), .dailyLimit)
    }
    
    // Without an access hash the upload ends before any request. Such a story used to block the queue.
    func testAnUploadThatEndsWithoutARequestIsNotPublished() {
        self.launch(accountAccessHash: nil, with: [1])
        
        self.waitForReason(.other(errorCode: nil), stableId: 1)
        XCTAssertEqual(self.sentStoryCount(), 0)
    }
    
    func testAPublishedStoryIsNotMarked() {
        var state = Stories.LocalState(items: [self.story(stableId: 1)])
        state.keepAsNotPublished(stableId: 2, errorCode: "STORIES_TOO_MUCH")
        
        XCTAssertNil(state.notPublished)
    }
    
    func testAStoppedStoryStaysAndAStoppedBotPreviewLeaves() {
        let botPreview = Stories.PendingTarget.botPreview(
            id: StateSyncFixture.accountPeerId,
            language: nil
        )
        var state = Stories.LocalState(items: [
            self.story(stableId: 1),
            self.story(stableId: 2, target: botPreview),
            self.story(stableId: 3, target: botPreview)
        ])
        state.stopUpload(stableId: 1)
        state.stopUpload(stableId: 2)
        
        XCTAssertEqual(state.items.map(\.stableId), [1, 3])
        XCTAssertEqual(state.notPublishedReason(stableId: 1), .other(errorCode: nil))
        XCTAssertEqual(state.withoutNotPublished().items.map(\.stableId), [3])
    }
    
    func testAQueueStoredByAnOlderVersionOpens() throws {
        struct OlderLocalState: Codable {
            let items: [Stories.PendingItem]
        }
        
        let stored = try XCTUnwrap(CodableEntry(OlderLocalState(items: [self.story(stableId: 1)])))
        let state = try XCTUnwrap(stored.get(Stories.LocalState.self))
        
        XCTAssertEqual(state.withoutNotPublished().items.map(\.stableId), [1])
    }
}

private extension StoryNotPublishedTests {
    func launch(
        accountAccessHash: Int64? = 1,
        with stableIds: [Int32],
        prepare: (inout Stories.LocalState) -> Void = { _ in }
    ) {
        self.fixture.seedPeers([StateSyncFixture.makeUser(
            id: StateSyncFixture.accountPeerId,
            accessHash: accountAccessHash,
            firstName: "Account"
        )])
        var state = Stories.LocalState(items: stableIds.map { self.story(stableId: $0) })
        prepare(&state)
        self.fixture.transaction { transaction -> Void in
            transaction.setLocalStoryState(state: CodableEntry(state))
        }
        
        self.makeStateManager()
        self.pendingStoryManager = PendingStoryManager(
            postbox: self.fixture.postbox,
            network: self.network,
            accountPeerId: StateSyncFixture.accountPeerId,
            stateManager: self.stateManager,
            messageMediaPreuploadManager: MessageMediaPreuploadManager(),
            revalidationContext: MediaReferenceRevalidationContext(),
            auxiliaryMethods: StateSyncFixture.makeAuxiliaryMethods()
        )
    }
    
    // A dice needs no file upload, so the refusal of the story itself is the only answer to script.
    func story(
        stableId: Int32,
        target: Stories.PendingTarget = .myStories
    ) -> Stories.PendingItem {
        return Stories.PendingItem(
            target: target,
            stableId: stableId,
            timestamp: self.baseDate,
            media: TelegramMediaDice(emoji: "🎲"),
            mediaAreas: [],
            text: "",
            entities: [],
            embeddedStickers: [],
            pin: false,
            privacy: EngineStoryPrivacy(base: .everyone, additionallyIncludePeers: []),
            isForwardingDisabled: false,
            period: 86400,
            randomId: Int64(stableId),
            forwardInfo: nil,
            folders: [],
            music: nil,
            uploadInfo: nil
        )
    }
    
    func localState() -> Stories.LocalState {
        let state = self.fixture.transaction { transaction -> Stories.LocalState? in
            return transaction.getLocalStoryState()?.get(Stories.LocalState.self)
        }
        return (state ?? nil) ?? Stories.LocalState(items: [])
    }
    
    func queuedIds() -> [Int32] {
        return self.localState().items.map(\.stableId)
    }
    
    func sentStoryCount() -> Int {
        return self.server.requestNames.filter { $0 == self.sendStory }.count
    }
    
    func updateLocalState(_ update: (inout Stories.LocalState) -> Void) {
        var state = self.localState()
        update(&state)
        self.fixture.transaction { transaction -> Void in
            transaction.setLocalStoryState(state: CodableEntry(state))
        }
    }
    
    // Turns the main run loop: the queue works on the main thread.
    func waitForReason(
        _ reason: StoryNotPublishedReason,
        stableId: Int32,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date(timeIntervalSinceNow: 10.0)
        while self.localState().notPublishedReason(stableId: stableId) != reason {
            guard Date() < deadline else {
                XCTFail("the story has no such reason, the queue: \(self.queuedIds())", file: file, line: line)
                return
            }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
    }
}
