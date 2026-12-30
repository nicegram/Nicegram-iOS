import TelegramCore

public extension EngineRawMessage {
    func textToTranslate() -> String {
        textToTranslate(richText: richText)
    }
}

extension EngineRawMessage {
    // A message with a list, a heading or a table has an empty `text`: all of its content is in the page.
    func textToTranslate(richText: RichTextMessageAttribute?) -> String {
        let page = richText.map { $0.fullInstantPage ?? $0.instantPage }
        return (transcribedText() ?? "")
            .appending("\n")
            .appending(text)
            .appending("\n")
            .appending(page?.textToTranslate() ?? "")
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
}
