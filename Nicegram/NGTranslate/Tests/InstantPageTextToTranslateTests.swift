import TelegramCore
import XCTest
@testable import NGTranslate

final class InstantPageTextToTranslateTests: XCTestCase {
    func testAHeadingAndAListKeepTheirLines() {
        let text = self.text(of: [
            .heading(text: .plain("Plan"), level: 1),
            .paragraph(.concat([.plain("For "), .bold(.plain("today"))])),
            .list(items: [.text(.plain("Tea"), nil, nil), .text(.plain("Bread"), nil, nil)], ordered: false),
            .list(items: [.text(.plain("First"), nil, nil), .blocks([.paragraph(.plain("Second"))], nil, nil)], ordered: true),
        ])

        XCTAssertEqual(text, "Plan\nFor today\n• Tea\n• Bread\n1. First\n2. Second")
    }

    func testAQuoteASpoilerSectionAndATableAreNotLost() {
        let row = InstantPageTableRow(cells: ["Name", "Price"].map {
            InstantPageTableCell(text: .plain($0), header: true, alignment: .left, verticalAlignment: .top, colspan: 1, rowspan: 1)
        })
        let text = self.text(of: [
            .blockQuote(blocks: [.paragraph(.plain("Quote"))], caption: .plain("Author"), collapsed: true),
            .details(title: .plain("More"), blocks: [.paragraph(.plain("Hidden"))], expanded: false),
            .table(title: .empty, rows: [row], bordered: true, striped: false, compact: false),
        ])

        XCTAssertEqual(text, "Quote\nAuthor\nMore\nHidden\nName | Price")
    }

    // An empty text hides the button, so a page with nothing to translate must give one.
    func testAPageWithoutWordsHasNoText() {
        XCTAssertEqual(self.text(of: [.divider, .paragraph(.plain(" \n")), .list(items: [.unknown], ordered: true)]), "")
    }

    private func text(of blocks: [InstantPageBlock]) -> String {
        InstantPage(blocks: blocks, media: [:], isComplete: true, rtl: false, url: "", views: nil).textToTranslate()
    }
}
