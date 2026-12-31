import XCTest
@testable import NGTranslate

final class GoogleTranslationRequestTests: XCTestCase {
    private let engine = GoogleTranslationEngine()

    // Telegram's own message limit. As a query item this text made a URL of about 25 KB, and the endpoint
    // answers HTTP 400 above 16 KB: the user saw "Sorry, translation unavailable".
    func testALongRussianMessageStaysOutOfTheUrl() throws {
        let request = try self.engine.makeRequest(
            text: String(repeating: "я", count: 4096),
            targetLanguage: "en"
        )

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertLessThan(try XCTUnwrap(request.url).absoluteString.utf8.count, 200)
    }

    func testTheRequestHasTheTimeLimit() throws {
        let request = try self.engine.makeRequest(text: "text", targetLanguage: "en")

        XCTAssertEqual(request.timeoutInterval, 15.0)
    }

    func testTheBodyCarriesTheWholeText() throws {
        let long = String(repeating: "Сегодня хорошая погода. ", count: 170)
        for text in [long, "50% & more + a gift = 100? #sale", "Привет.\n\nКак дела? 🙂"] {
            let request = try self.engine.makeRequest(
                text: text,
                targetLanguage: "en"
            )

            XCTAssertEqual(try self.bodyText(request), text)
        }
    }

    func testTheUrlKeepsTheTargetLanguage() throws {
        let expected = ["en": "en", "pt-br": "pt", "ru-raw": "ru", "zh": "zh-CN", "zh-hant": "zh-TW"]
        for (language, code) in expected {
            let request = try self.engine.makeRequest(
                text: "text",
                targetLanguage: language
            )

            let components = URLComponents(
                url: try XCTUnwrap(request.url),
                resolvingAgainstBaseURL: false
            )
            let items = components?.queryItems ?? []
            XCTAssertEqual(items.first(where: { $0.name == "tl" })?.value, code)
            XCTAssertNil(items.first(where: { $0.name == "q" }))
        }
    }

    /// The one form field of the body, read as a server reads it: split at `&` and `=` before decoding.
    private func bodyText(_ request: URLRequest) throws -> String {
        let body = try XCTUnwrap(request.httpBody.flatMap { String(data: $0, encoding: .utf8) })
        let fields = body.components(separatedBy: "&")
        XCTAssertEqual(fields.count, 1)
        let parts = try XCTUnwrap(fields.first).components(separatedBy: "=")
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts.first, "q")
        return try XCTUnwrap(parts.last?.removingPercentEncoding)
    }
}
