import SwiftSignalKit
import TelegramCore
import XCTest
@testable import SaveToCameraRoll

final class SaveToPhotosTests: XCTestCase {
    /// A refused save writes to `Logger.shared`, which traps while no logger is installed.
    private static let isLoggerInstalled: Bool = {
        let path = NSTemporaryDirectory() + "SaveToPhotosTests-logs"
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

    override func setUp() {
        super.setUp()
        XCTAssertTrue(Self.isLoggerInstalled)
    }

    func testAnAssetPhotosAcceptedIsSaved() {
        XCTAssertEqual(results(photosAnswer: (true, nil), isAssetRequested: true), [true])
    }

    /// Photos answers so for a video the system cannot play. The screens showed "Saved" for it.
    func testAnAssetPhotosRefusedIsNotSaved() {
        let error = NSError(domain: "PHPhotosErrorDomain", code: 3302)

        XCTAssertEqual(results(photosAnswer: (false, error), isAssetRequested: true), [false])
    }

    /// The file was not read or copied, for example with a full disk: Photos runs the empty change block successfully.
    func testNothingAskedOfPhotosIsNotSaved() {
        XCTAssertEqual(results(photosAnswer: (true, nil), isAssetRequested: false), [false])
    }

    /// A media without a file: the signal completed at once and the screens showed "Saved".
    func testACompletionWithoutAnAssetIsAnError() {
        let outcome = outcome(isAssetSaved: false, signal: .complete())

        XCTAssertEqual(outcome.events, ["notSaved"])
        XCTAssertEqual(outcome.presentedErrors, [.notSaved])
    }

    func testACompletionWithAnAssetIsSaved() {
        let outcome = outcome(isAssetSaved: true, signal: .single(1.0))

        XCTAssertEqual(outcome.events, ["1.0", "saved"])
        XCTAssertEqual(outcome.presentedErrors, [])
    }

    func testAnErrorIsPresentedOnce() {
        let outcome = outcome(isAssetSaved: false, signal: .fail(.notSaved))

        XCTAssertEqual(outcome.events, ["notSaved"])
        XCTAssertEqual(outcome.presentedErrors, [.notSaved])
    }

    /// A download status that came after the whole file replaced the running save, and a saved asset ended as an error.
    func testNothingComesAfterTheWholeFile() {
        let states = ValuePipe<(FetchMediaDataState, Bool)>()
        var events: [String] = []
        let disposable = (states.signal()
        |> endWithWholeFile()).start(
            next: { state, _ in
                switch state {
                case let .data(data):
                    events.append(data.isComplete ? "whole" : "part")
                case let .progress(value):
                    events.append("\(value)")
                }
            },
            completed: { events.append("end") }
        )

        states.putNext((.progress(0.5), false))
        states.putNext((data(isComplete: false), false))
        states.putNext((data(isComplete: true), false))
        states.putNext((.progress(1.0), false))
        disposable.dispose()

        XCTAssertEqual(events, ["0.5", "part", "whole", "end"])
    }

    private func data(isComplete: Bool) -> FetchMediaDataState {
        .data(
            EngineMediaResource.ResourceData(
                path: "",
                availableSize: 0,
                isComplete: isComplete
            )
        )
    }

    private func outcome(
        isAssetSaved: Bool,
        signal: Signal<Float, SaveToCameraRollError>
    ) -> (events: [String], presentedErrors: [SaveToCameraRollError]) {
        var events: [String] = []
        var presentedErrors: [SaveToCameraRollError] = []
        let _ = (signal
        |> failWithoutAsset(
            isAssetSaved: { isAssetSaved },
            presentError: { presentedErrors.append($0) }
        )).start(
            next: { events.append("\($0)") },
            error: { events.append("\($0)") },
            completed: { events.append("saved") }
        )
        return (events, presentedErrors)
    }

    private func results(
        photosAnswer: (isSuccess: Bool, error: Error?),
        isAssetRequested: Bool
    ) -> [Bool] {
        var results: [Bool] = []
        saveToPhotos(
            completion: { results.append($0) },
            performChanges: { changes, completion in
                changes()
                completion(photosAnswer.isSuccess, photosAnswer.error)
            },
            requestAsset: { isAssetRequested }
        )
        return results
    }
}
