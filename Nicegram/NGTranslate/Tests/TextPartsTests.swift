import XCTest
@testable import NGTranslate

final class TextPartsTests: XCTestCase {
    func testAMessageIsOnePart() {
        let text = String(repeating: "я", count: 4096)

        XCTAssertEqual(text.translationParts(), [text])
        XCTAssertEqual("".translationParts(), [""])
    }

    func testTheTextIsCutAfterALineOrElseAfterAWord() {
        XCTAssertEqual("one two\nthree four".translationParts(maxLength: 12), ["one two\n", "three four"])
        XCTAssertEqual("one two three".translationParts(maxLength: 9), ["one two ", "three"])
        XCTAssertEqual("abcdefgh".translationParts(maxLength: 3), ["abc", "def", "gh"])
    }

    func testThePartsPutTogetherAreTheText() {
        let text = String(repeating: "Сегодня хорошая погода 🙂.\n\n", count: 40) + String(repeating: "a", count: 90)
        for maxLength in 1 ... 60 {
            let parts = text.translationParts(maxLength: maxLength)

            XCTAssertEqual(parts.joined(), text)
            XCTAssertLessThanOrEqual(parts.map(\.count).max() ?? 0, maxLength)
        }
    }

    // The service here drops the spaces around its answer, and the paragraphs still stay apart.
    func testTheTranslationKeepsTheLinesOfTheText() async throws {
        var asked: [String] = []
        let translation = try await "one two\n\nthree\nfour".translatedByParts(maxLength: 9) { part in
            asked.append(part)
            return part.uppercased()
        }

        XCTAssertEqual(asked, ["one two", "three", "four"])
        XCTAssertEqual(translation, "ONE TWO\n\nTHREE\nFOUR")
    }

    func testAPartThatFailsIsNotLeftOutInSilence() async {
        do {
            let translation = try await "one two".translatedByParts(maxLength: 4) { part in
                guard part == "one" else {
                    throw CancellationError()
                }
                return part
            }
            XCTFail("Got \(translation)")
        } catch {}
    }
}
