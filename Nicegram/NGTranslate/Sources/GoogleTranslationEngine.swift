import Foundation
import NGCore
import NGLogging

private let logTag = extractNameFromPath(#file)

// Only RFC 3986 unreserved characters survive unescaped. `urlQueryAllowed` keeps `&`, `+` and `=`,
// which the endpoint would then read as form syntax instead of as part of the text.
private let unreservedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

struct GoogleTranslationEngine: TranslationEngine {}

extension GoogleTranslationEngine {
    // `sourceLanguage` goes unused on purpose: Google detects the source itself (`sl=auto`).
    func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String {
        try await text.translatedByParts { part in
            try await translatePart(
                part,
                to: targetLanguage
            )
        }
    }

    // The text goes in the body: the endpoint answers HTTP 400 to a URL over 16 KB, and percent-encoding
    // makes six characters of each Cyrillic letter, so a Russian message of about 3,100 characters was over it.
    func makeRequest(
        text: String,
        targetLanguage: String
    ) throws -> URLRequest {
        let query = try [
            "client=gtx",
            "sl=auto",
            "tl=\(percentEncoded(googleLanguageCode(targetLanguage)))",
            "dt=t",
        ].joined(separator: "&")
        let url = try URL(string: "https://translate.googleapis.com/translate_a/single?\(query)").unwrap()

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = translationTimeLimit
        request.httpBody = try Data("q=\(percentEncoded(text))".utf8)
        request.setValue(
            "application/x-www-form-urlencoded; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        return request
    }
}

private extension GoogleTranslationEngine {
    func translatePart(
        _ text: String,
        to targetLanguage: String
    ) async throws -> String {
        let request = try makeRequest(
            text: text,
            targetLanguage: targetLanguage
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw UnexpectedError()
        }
        let translation = try parseTranslation(from: data)
        guard !translation.isEmpty else {
            throw UnexpectedError()
        }
        return translation
    }

    func googleLanguageCode(_ code: String) -> String {
        switch normalizedLanguageCode(code) {
        case "zh", "zh-hans":
            return "zh-CN"
        case "zh-hant":
            return "zh-TW"
        default:
            // Google takes base codes for everything but Chinese: https://cloud.google.com/translate/docs/languages
            return baseLanguageCode(code)
        }
    }

    // Shape: [[["translated", "source", …], …], …]. Longer input comes back split into one chunk
    // per sentence, so every chunk has to be joined back together.
    func parseTranslation(from data: Data) throws -> String {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [Any],
              let chunks = root.first as? [Any] else {
            ngLog("Unexpected translate response format", logTag)
            throw UnexpectedError()
        }
        return chunks
            .compactMap { ($0 as? [Any])?.first as? String }
            .joined()
    }

    func percentEncoded(_ value: String) throws -> String {
        try value.addingPercentEncoding(withAllowedCharacters: unreservedCharacters).unwrap()
    }
}
