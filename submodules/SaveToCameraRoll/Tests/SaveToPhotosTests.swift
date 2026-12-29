import XCTest
@testable import SaveToCameraRoll

final class SaveToPhotosTests: XCTestCase {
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
