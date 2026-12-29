import TelegramCore

public extension EngineRawMessage {
    func textToTranslate() -> String {
        (transcribedText() ?? "")
            .appending("\n")
            .appending(text)
            .appending("\n")
            .appending(richText() ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension EngineRawMessage {
    func transcribedText() -> String? {
        for attribute in attributes {
            if let attribute = attribute as? AudioTranscriptionMessageAttribute {
                return attribute.text.isEmpty ? nil : attribute.text
            }
        }
        return nil
    }

    // A message with a list, a heading or a table has an empty `text`: all of its content is in the page.
    func richText() -> String? {
        let attribute = attributes
            .compactMap { $0 as? RichTextMessageAttribute }
            .first
        return attribute.map { ($0.fullInstantPage ?? $0.instantPage).textToTranslate() }
    }
}
