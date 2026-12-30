import Foundation

// The longest message Telegram sends, and the longest text the Google endpoint was seen to translate whole.
// Pages can be longer; the endpoint's real limit is not known.
let translationPartMaxLength = 4096

extension String {
    // The parts put together are the text. A part ends after a line, or after a word when one line is over the limit.
    func translationParts(maxLength: Int = translationPartMaxLength) -> [String] {
        var parts: [String] = []
        var rest = self[...]
        while let limit = rest.index(
            rest.startIndex,
            offsetBy: maxLength,
            limitedBy: rest.endIndex
        ), limit < rest.endIndex {
            let part = rest[..<limit]
            let separator = part.lastIndex(of: "\n") ?? part.lastIndex(of: " ")
            let end = separator.map { rest.index(after: $0) } ?? limit
            parts.append(String(rest[..<end]))
            rest = rest[end...]
        }
        parts.append(String(rest))
        return parts
    }

    func translatedByParts(
        maxLength: Int = translationPartMaxLength,
        translate: (String) async throws -> String
    ) async throws -> String {
        let parts = translationParts(maxLength: maxLength)
        guard parts.count > 1 else {
            return try await translate(self)
        }
        var translation = ""
        for part in parts {
            let text = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                translation += part
                continue
            }
            // A service may drop the line break a part ends with, and two paragraphs would become one.
            translation += try await translate(text).trimmingCharacters(in: .whitespacesAndNewlines)
            translation += part.trailingWhitespace()
        }
        return translation
    }
}

private extension String {
    func trailingWhitespace() -> String {
        String(reversed().prefix(while: \.isWhitespace).reversed())
    }
}
