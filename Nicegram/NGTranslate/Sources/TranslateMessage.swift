import AccountContext
import SwiftSignalKit
import TelegramCore

// Nothing shows while the page loads, so past this the part the app already has gets translated.
private let fullPageTimeLimit = 5.0

public extension EngineRawMessage {
    func nicegramTranslation(
        context: AccountContext,
        toLang: String
    ) -> Signal<String, Error> {
        loadedRichText(context: context)
        |> castError(Error.self)
        |> mapToSignal { richText in
            nicegramTranslate(
                self.textToTranslate(richText: richText),
                toLang: toLang
            )
        }
    }
}

private extension EngineRawMessage {
    // A long message with formatting arrives as its opening part. "Show more" loads the rest, and so does this.
    func loadedRichText(context: AccountContext) -> Signal<RichTextMessageAttribute?, NoError> {
        guard let richText, richText.fullInstantPage == nil, !richText.instantPage.isComplete else {
            return .single(self.richText)
        }
        return context.engine.messages.requestFullRichText(id: id)
        |> timeout(
            fullPageTimeLimit,
            queue: .mainQueue(),
            alternate: .single(nil)
        )
        |> take(1)
        |> map { $0 ?? richText }
    }
}
