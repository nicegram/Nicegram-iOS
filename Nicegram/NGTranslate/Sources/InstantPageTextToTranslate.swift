import Foundation
import TelegramCore

extension InstantPage {
    // `InstantPage.plainText` is made for drafts and has no lists, headings or tables.
    func textToTranslate() -> String {
        blocks.textLines().joined(separator: "\n")
    }
}

private extension [InstantPageBlock] {
    func textLines() -> [String] {
        flatMap { $0.textLines() }
    }
}

private extension InstantPageBlock {
    func textLines() -> [String] {
        switch self {
        case let .footer(text),
             let .header(text),
             let .heading(text, _),
             let .kicker(text),
             let .paragraph(text),
             let .preformatted(text, _),
             let .subheader(text),
             let .subtitle(text),
             let .title(text):
            return text.textLines()
        case let .blockQuote(blocks, caption, _):
            return blocks.textLines() + caption.textLines()
        case let .pullQuote(text, caption):
            return text.textLines() + caption.textLines()
        case let .list(items, ordered):
            return items.enumerated().flatMap { index, item in
                item.textLines(marker: ordered ? "\(index + 1). " : "• ")
            }
        case let .table(title, rows, _, _, _):
            return title.textLines() + rows.compactMap { $0.textLine() }
        case let .details(title, blocks, _):
            return title.textLines() + blocks.textLines()
        case let .cover(block):
            return block.textLines()
        case let .collage(items, caption),
             let .slideshow(items, caption):
            return items.textLines() + caption.text.textLines()
        case let .audio(_, caption),
             let .document(_, caption),
             let .image(_, caption, _, _, _),
             let .video(_, caption, _, _, _):
            return caption.text.textLines()
        default:
            return []
        }
    }
}

private extension InstantPageListItem {
    func textLines(marker: String) -> [String] {
        let lines: [String]
        switch self {
        case let .blocks(blocks, _, _):
            lines = blocks.textLines()
        case let .text(text, _, _):
            lines = text.textLines()
        case .unknown:
            lines = []
        }
        guard let firstLine = lines.first else {
            return []
        }
        return [marker + firstLine] + lines.dropFirst()
    }
}

private extension InstantPageTableRow {
    func textLine() -> String? {
        let texts = cells
            .flatMap { $0.text?.textLines() ?? [] }
        return texts.isEmpty ? nil : texts.joined(separator: " | ")
    }
}

private extension RichText {
    func textLines() -> [String] {
        let text = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? [] : [text]
    }
}
