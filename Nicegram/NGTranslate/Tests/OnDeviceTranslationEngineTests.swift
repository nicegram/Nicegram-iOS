import SwiftSignalKit
import TelegramCore
import XCTest
@testable import NGTranslate

final class OnDeviceTranslationEngineTests: XCTestCase {
    override func tearDown() {
        engineExperimentalInternalTranslationService = nil
        super.tearDown()
    }

    // The app waited here for good: the user tapped Translate and saw neither a translation nor an error.
    func testASessionThatNeverAnswersEndsWithAnError() async {
        engineExperimentalInternalTranslationService = TranslationServiceStub(answer: .never())

        do {
            let translation = try await OnDeviceTranslationEngine(timeLimit: 0.05).translate(
                "Привет",
                from: "ru",
                to: "en"
            )
            XCTFail("Got \(translation)")
        } catch {}
    }

    func testAnAnswerWithinTheLimitIsTheTranslation() async throws {
        engineExperimentalInternalTranslationService = TranslationServiceStub(answer: .single([AnyHashable(0): "Hello"]))

        let translation = try await OnDeviceTranslationEngine(timeLimit: 5.0).translate(
            "Привет",
            from: "ru",
            to: "en"
        )

        XCTAssertEqual(translation, "Hello")
    }

    func testOnlyTheDownloadWaitsWithoutALimit() {
        XCTAssertEqual(self.timeLimit(of: .onDevice), 15.0)
        XCTAssertEqual(self.timeLimit(of: .onDeviceWithDownload), .some(nil))
    }
}

private extension OnDeviceTranslationEngineTests {
    // `nil` is another engine, `.some(nil)` is this one without a limit.
    func timeLimit(of kind: TranslationEngineKind) -> Double?? {
        (kind.toEngine() as? OnDeviceTranslationEngine).map { $0.timeLimit }
    }
}

private final class TranslationServiceStub: ExperimentalInternalTranslationService {
    private let answer: Signal<[AnyHashable: String]?, NoError>

    init(answer: Signal<[AnyHashable: String]?, NoError>) {
        self.answer = answer
    }

    func translate(
        texts: [AnyHashable: String],
        fromLang: String,
        toLang: String
    ) -> Signal<[AnyHashable: String]?, NoError> {
        self.answer
    }
}
