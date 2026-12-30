import Foundation
import TelegramCore

extension InstantPage {
    // `InstantPage.plainText` is made for drafts and has no lists, headings or tables. Telegram's own
    // `instantPageTranslationText` reads the same blocks, but it is made for language detection: it has no list marks.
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
             let .thinking(text),
             let .title(text):
            return text.textLines()
        case let .blockQuote(blocks, caption, _):
            return blocks.textLines() + caption.textLines()
        case let .pullQuote(text, caption):
            return text.textLines() + caption.textLines()
        case let .list(items, ordered):
            let markers = items.markers(ordered: ordered)
            return zip(items, markers).flatMap { $0.textLines(marker: $1) }
        case let .table(title, rows, _, _, _):
            return title.textLines() + rows.compactMap { $0.textLine() }
        case let .details(title, blocks, _):
            return title.textLines() + blocks.textLines()
        case let .cover(block):
            return block.textLines()
        case let .collage(items, caption),
             let .postEmbed(_, _, _, _, _, items, caption),
             let .slideshow(items, caption):
            return items.textLines() + caption.text.textLines()
        case let .audio(_, caption),
             let .document(_, caption),
             let .image(_, caption, _, _, _),
             let .map(_, _, _, _, caption),
             let .video(_, caption, _, _, _),
             let .webEmbed(_, _, _, caption, _, _, _):
            return caption.text.textLines()
        // Listed one by one, so that a new kind of block does not compile until it is decided on.
        case .anchor,
             .authorDate,
             .buttonRow,
             .channelBanner,
             .divider,
             .formula,
             .relatedArticles,
             .unsupported:
            return []
        }
    }
}

private extension [InstantPageListItem] {
    // The same marks as in the bubble: a list that has its own numbers can start at any of them and skip some.
    func markers(ordered: Bool) -> [String] {
        let hasNumbers = contains { $0.checked == nil && $0.num?.isEmpty == false }
        return enumerated().map { index, item in
            if let checked = item.checked {
                return checked ? "☑ " : "☐ "
            }
            guard ordered else {
                return "• "
            }
            guard hasNumbers else {
                return "\(index + 1). "
            }
            guard let number = item.num, !number.isEmpty else {
                return ""
            }
            return "\(number). "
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
    // An empty cell keeps its place: without it the next ones would move under other columns.
    func textLine() -> String? {
        let texts = cells.map { $0.text?.trimmedText() ?? "" }
        return texts.contains { !$0.isEmpty } ? texts.joined(separator: " | ") : nil
    }
}

private extension RichText {
    func textLines() -> [String] {
        let text = trimmedText()
        return text.isEmpty ? [] : [text]
    }

    func trimmedText() -> String {
        plainText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
