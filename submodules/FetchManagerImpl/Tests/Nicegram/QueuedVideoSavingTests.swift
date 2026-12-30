import AccountContext
import Postbox
import RangeSet
import SwiftSignalKit
import XCTest
@testable import FetchManagerImpl
@testable import TelegramCore

/// The queue loads the videos of a chat one after another. The wish to save belonged to the request that happened to
/// start a download, so a video that waited its turn was loaded and never saved. The queue and the media box are real
/// here, only the network, the gallery and Telegram's auto-save are replaced.
final class QueuedVideoSavingTests: XCTestCase {
    private let chat = PeerId(
        namespace: Namespaces.Peer.CloudUser,
        id: PeerId.Id._internalFromInt64Value(1)
    )
    private var directory: URL!
    private let gallery = Atomic<[SavedVideo]>(value: [])
    private let isSettingOn = Atomic<Bool>(value: true)
    private var manager: FetchManagerImpl!
    private var network: VideoNetwork!
    private let otherChat = PeerId(
        namespace: Namespaces.Peer.CloudUser,
        id: PeerId.Id._internalFromInt64Value(2)
    )
    private var postbox: Postbox!
    private var requests: [Disposable] = []
    private let telegramAutoSave = TelegramAutoSave()

    /// The queue writes to `Logger.shared`, which traps while no logger is installed.
    private static let isLoggerInstalled: Bool = {
        let path = NSTemporaryDirectory() + "QueuedVideoSavingTests-logs"
        try? FileManager.default.createDirectory(
            atPath: path,
            withIntermediateDirectories: true
        )
        let logger = Logger(
            rootPath: path,
            basePath: path
        )
        logger.logToFile = false
        logger.logToConsole = false
        Logger.setSharedLogger(logger)
        return true
    }()

    override func setUpWithError() throws {
        try super.setUpWithError()
        XCTAssertTrue(Self.isLoggerInstalled)
        initializeAccountManagement()

        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueuedVideoSavingTests-" + UUID().uuidString)
        postbox = try openedPostbox()
        network = VideoNetwork(mediaBox: postbox.mediaBox)
        manager = FetchManagerImpl(
            postbox: postbox,
            storeManager: telegramAutoSave
        )
    }

    override func tearDownWithError() throws {
        requests.forEach { $0.dispose() }
        requests = []
        manager = nil
        network = nil
        if let postbox {
            let _ = try firstValue(of: postbox.transaction { _ in })
            let _ = try firstValue(of: postbox.mediaBox.storageBox.all())
            let _ = try firstValue(of: postbox.mediaBox.cacheStorageBox.all())
            postbox.mediaBox.dataQueue.sync {}
        }
        postbox = nil
        Postbox.sharedQueue.sync {}
        try? FileManager.default.removeItem(at: directory)
        try super.tearDownWithError()
    }

    func testAVideoThatWaitedIsSavedWithItsOwnChat() {
        request(1, isSaved: true)
        request(2, in: otherChat, isSaved: true)
        finish(1)
        finish(2)

        XCTAssertEqual(savedVideos(), [
            SavedVideo(chat: chat, id: 1),
            SavedVideo(chat: otherChat, id: 2)
        ])
    }

    /// For example a video of a chat that forbids saving, waiting behind an ordinary one.
    func testAWaitedVideoIsNotSavedForAnotherOne() {
        request(1, isSaved: true)
        request(2, in: otherChat, isSaved: false)
        finish(1)
        finish(2)

        XCTAssertEqual(savedVideos(), [SavedVideo(chat: chat, id: 1)])
    }

    /// The ordinary video leaves the queue when it scrolls away, and that starts the next one.
    func testAVideoStartedByTheEndOfAnotherRequestIsNotSaved() {
        let first = request(1, isSaved: true, isTapped: false)
        request(2, in: otherChat, isSaved: false, isTapped: false)
        first.dispose()
        finish(2)

        XCTAssertEqual(savedVideos(), [])
    }

    func testAPausedVideoIsSavedAfterItResumes() {
        request(1, isSaved: true)
        waitUntil(network.isLoading(1))
        manager.toggleInteractiveFetchPaused(
            resourceId: video(1).id.stringRepresentation,
            isPaused: true
        )
        waitUntil(!network.isLoading(1))
        manager.toggleInteractiveFetchPaused(
            resourceId: video(1).id.stringRepresentation,
            isPaused: false
        )
        finish(1)

        XCTAssertEqual(savedVideos(), [SavedVideo(chat: chat, id: 1)])
    }

    func testAVideoRaisedAboveAnotherOneIsSavedAndSoIsTheOther() {
        request(1, isSaved: true)
        request(2, isSaved: true)
        manager.raisePriority(resourceId: video(2).id.stringRepresentation)
        finish(2)
        finish(1)

        XCTAssertEqual(savedVideos(), [
            SavedVideo(chat: chat, id: 2),
            SavedVideo(chat: chat, id: 1)
        ])
    }

    func testACancelledVideoIsNotSaved() {
        request(1, isSaved: true)
        request(2, isSaved: true)
        manager.cancelInteractiveFetches(resourceId: video(2).id.stringRepresentation)
        finish(1)

        XCTAssertEqual(savedVideos(), [SavedVideo(chat: chat, id: 1)])
        XCTAssertFalse(network.isLoading(2))
    }

    func testACancelledWishDoesNotReturnWithTheVideo() {
        request(1, isSaved: true)
        waitUntil(network.isLoading(1))
        manager.cancelInteractiveFetches(resourceId: video(1).id.stringRepresentation)
        waitUntil(!network.isLoading(1))
        request(1, isSaved: false)
        finish(1)

        XCTAssertEqual(savedVideos(), [])
    }

    func testAVideoIsSavedWhenAskedDuringItsDownload() {
        request(1, isSaved: false, isTapped: false)
        waitUntil(network.isLoading(1))
        request(1, isSaved: true)
        finish(1)

        XCTAssertEqual(savedVideos(), [SavedVideo(chat: chat, id: 1)])
    }

    /// The person taps two videos, leaves the chat and returns when automatic download is on: the new bubble of the
    /// second video asks for it too, without this save but with Telegram's.
    func testATappedVideoIsSavedOnceWhenItsBubbleLoadsItToo() {
        request(1, isSaved: true)
        request(2, isSaved: true)
        request(2, isSaved: false, isTapped: false, hasTelegramAutoSave: true)
        finish(1)
        finish(2)

        XCTAssertEqual(savedVideos(), [
            SavedVideo(chat: chat, id: 1),
            SavedVideo(chat: chat, id: 2)
        ])
        XCTAssertEqual(telegramAutoSave.videos, [])
    }

    func testTelegramAutoSaveStaysWhenOurSettingIsOff() {
        let _ = isSettingOn.swap(false)
        request(1, isSaved: true, hasTelegramAutoSave: true)
        finish(1)
        let _ = isSettingOn.swap(true)

        XCTAssertEqual(savedVideos(), [])
        XCTAssertEqual(telegramAutoSave.videos, [1])
    }
}

private extension QueuedVideoSavingTests {
    @discardableResult
    func request(
        _ id: Int64,
        in chat: PeerId? = nil,
        isSaved: Bool,
        isTapped: Bool = true,
        hasTelegramAutoSave: Bool = false
    ) -> Disposable {
        let chat = chat ?? self.chat
        let messageId = MessageId(
            peerId: chat,
            namespace: Namespaces.Message.Cloud,
            id: Int32(id)
        )
        let request = manager.interactivelyFetched(
            category: .file,
            location: .chat(chat),
            locationKey: .messageId(messageId),
            mediaReference: .message(
                message: MessageReference(content: .message(
                    peer: .user(
                        id: chat.id._internalGetInt64Value(),
                        accessHash: 0
                    ),
                    author: nil,
                    id: messageId,
                    timestamp: 1,
                    incoming: true,
                    secret: false,
                    threadId: nil
                )),
                media: file(id)
            ),
            resourceReference: .standalone(resource: video(id)),
            ranges: RangeSet<Int64>(0 ..< Int64.max),
            statsCategory: .video,
            elevatedPriority: false,
            userInitiated: isTapped,
            storeToDownloadsPeerId: hasTelegramAutoSave ? chat : nil,
            saveVideo: isSaved ? saveVideo : nil
        ).start()
        requests.append(request)
        return request
    }

    var saveVideo: SaveDownloadedVideo {
        return { [gallery, isSettingOn] userLocation, mediaReference in
            guard isSettingOn.with({ $0 }), case let .peer(chat) = userLocation, let id = mediaReference.media.id?.id else {
                return false
            }
            let video = SavedVideo(
                chat: chat,
                id: id
            )
            let _ = gallery.modify { $0 + [video] }
            return true
        }
    }

    /// Lets the download of this video end, and the queue take the next one.
    func finish(_ id: Int64) {
        waitUntil(network.isLoading(id))
        network.finish(id)
        waitUntil(!network.isLoading(id))
        postbox.mediaBox.dataQueue.sync {}
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
    }

    /// A last video goes through the queue first: it starts only when the queue is done with the ones before it.
    func savedVideos() -> [SavedVideo] {
        let last = SavedVideo(chat: chat, id: 100)
        request(last.id, isSaved: true)
        finish(last.id)
        waitUntil(gallery.with { $0.contains(last) })
        return gallery.with { $0.filter { $0 != last } }
    }

    func file(_ id: Int64) -> TelegramMediaFile {
        TelegramMediaFile(
            fileId: MediaId(
                namespace: Namespaces.Media.LocalFile,
                id: id
            ),
            partialReference: nil,
            resource: video(id),
            previewRepresentations: [],
            videoThumbnails: [],
            immediateThumbnailData: nil,
            mimeType: "video/mp4",
            size: nil,
            attributes: [],
            alternativeRepresentations: []
        )
    }

    func video(_ id: Int64) -> LocalFileMediaResource {
        LocalFileMediaResource(fileId: id)
    }

    func waitUntil(
        _ condition: @autoclosure () -> Bool,
        line: UInt = #line
    ) {
        let deadline = Date(timeIntervalSinceNow: 10)
        var isMet = condition()
        while !isMet, deadline.timeIntervalSinceNow > 0 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
            isMet = condition()
        }
        XCTAssertTrue(isMet, line: line)
    }

    func openedPostbox() throws -> Postbox {
        let result = try firstValue(of: openPostbox(
            basePath: directory.path,
            seedConfiguration: telegramPostboxSeedConfiguration,
            encryptionParameters: ValueBoxEncryptionParameters(
                forceEncryptionIfNoSet: false,
                key: XCTUnwrap(ValueBoxEncryptionParameters.Key(data: Data(count: 32))),
                salt: XCTUnwrap(ValueBoxEncryptionParameters.Salt(data: Data(count: 16)))
            ),
            timestampForAbsoluteTimeBasedOperations: Int32(Date().timeIntervalSince1970),
            isMainProcess: true,
            isTemporary: false,
            isReadOnly: false,
            useCopy: false,
            useCaches: true,
            removeDatabaseOnError: false
        )
        |> filter { result in
            if case .upgrading = result {
                return false
            }
            return true
        })
        guard case let .postbox(postbox) = result else {
            throw CocoaError(.fileReadUnknown)
        }
        return postbox
    }

    func firstValue<T>(of signal: Signal<T, NoError>) throws -> T {
        let isDone = expectation(description: "The signal gave a value")
        let value = Atomic<T?>(value: nil)
        let disposable = (signal |> take(1)).start(
            next: { let _ = value.swap($0) },
            completed: { isDone.fulfill() }
        )
        defer { disposable.dispose() }
        wait(for: [isDone], timeout: 15)
        return try XCTUnwrap(value.with { $0 })
    }
}

private struct SavedVideo: Equatable {
    let chat: PeerId
    let id: Int64
}

private final class TelegramAutoSave: DownloadedMediaStoreManager {
    private let stored = Atomic<[Int64]>(value: [])

    var videos: [Int64] {
        stored.with { $0 }
    }

    func store(_ media: AnyMediaReference, timestamp: Int32, peerId: PeerId) {
        let _ = stored.modify { $0 + [media.media.id?.id ?? 0] }
    }
}

/// Holds every download until the test ends it.
private final class VideoNetwork {
    private typealias Download = Subscriber<MediaResourceDataFetchResult, MediaResourceDataFetchError>

    private let downloads: Atomic<[String: Download]>
    private let mediaBox: MediaBox

    init(mediaBox: MediaBox) {
        let downloads = Atomic<[String: Download]>(value: [:])
        self.downloads = downloads
        self.mediaBox = mediaBox
        mediaBox.fetchResource = { resource, _, _ in
            let id = resource.id.stringRepresentation
            return Signal { subscriber in
                let _ = downloads.modify { $0.merging([id: subscriber]) { $1 } }
                return ActionDisposable {
                    let _ = downloads.modify { $0.filter { $0.key != id } }
                }
            }
        }
    }
}

private extension VideoNetwork {
    func finish(_ id: Int64) {
        let download = downloads.with { $0[key(id)] }
        mediaBox.dataQueue.async {
            let data = Data(count: 8)
            download?.putNext(.dataPart(
                resourceOffset: 0,
                data: data,
                range: 0 ..< Int64(data.count),
                complete: true
            ))
            download?.putCompletion()
        }
    }

    func isLoading(_ id: Int64) -> Bool {
        downloads.with { $0[key(id)] != nil }
    }

    func key(_ id: Int64) -> String {
        LocalFileMediaResource(fileId: id).id.stringRepresentation
    }
}
