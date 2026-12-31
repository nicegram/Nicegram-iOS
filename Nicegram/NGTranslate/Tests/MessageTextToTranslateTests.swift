import TelegramCore
import XCTest
@testable import NGTranslate

final class MessageTextToTranslateTests: XCTestCase {
    // The button and the menu item check this text. It was empty here, so neither of them appeared.
    func testAMessageWithAListHasTheTextOfItsPage() {
        let message = self.message(
            attributes: [self.richText("Opening")],
            text: ""
        )

        XCTAssertEqual(message.textToTranslate(), "• Opening")
    }

    func testTheLoadedPageReplacesTheOpeningPart() {
        let opening = self.richText("Opening")
        let loaded = self.richText(
            "Opening",
            fullText: "Opening and the rest"
        )
        let message = self.message(
            attributes: [opening],
            text: ""
        )

        XCTAssertEqual(message.textToTranslate(richText: loaded), "• Opening and the rest")
    }

    func testAPlainMessageKeepsItsTextAndTranscription() {
        let transcription = AudioTranscriptionMessageAttribute(
            id: 1,
            text: "Spoken",
            isPending: false,
            didRate: false,
            error: nil
        )
        let message = self.message(
            attributes: [transcription],
            text: "Written"
        )

        XCTAssertEqual(message.textToTranslate(), "Spoken\nWritten")
        XCTAssertEqual(self.message(attributes: [], text: " \n").textToTranslate(), "")
    }
}

private extension MessageTextToTranslateTests {
    func richText(
        _ text: String,
        fullText: String? = nil
    ) -> RichTextMessageAttribute {
        RichTextMessageAttribute(
            instantPage: self.page(text),
            fullInstantPage: fullText.map { self.page($0) }
        )
    }

    func page(_ text: String) -> InstantPage {
        InstantPage(
            blocks: [.list(items: [.text(.plain(text), nil, nil)], ordered: false)],
            media: [:],
            isComplete: false,
            rtl: false,
            url: "",
            views: nil
        )
    }

    func message(
        attributes: [EngineMessage.Attribute],
        text: String
    ) -> EngineRawMessage {
        let peerId = EnginePeer.Id(
            namespace: Namespaces.Peer.CloudUser,
            id: EnginePeer.Id.Id._internalFromInt64Value(1)
        )
        return EngineRawMessage(
            stableId: 1,
            stableVersion: 0,
            id: EngineMessage.Id(
                peerId: peerId,
                namespace: Namespaces.Message.Cloud,
                id: 1
            ),
            globallyUniqueId: nil,
            groupingKey: nil,
            groupInfo: nil,
            threadId: nil,
            timestamp: 0,
            flags: [.Incoming],
            tags: [],
            globalTags: [],
            localTags: [],
            customTags: [],
            forwardInfo: nil,
            author: nil,
            text: text,
            attributes: attributes,
            media: [],
            peers: EngineSimpleDictionary(),
            associatedMessages: EngineSimpleDictionary(),
            associatedMessageIds: [],
            associatedMedia: [:],
            associatedThreadInfo: nil,
            associatedStories: [:]
        )
    }
}
