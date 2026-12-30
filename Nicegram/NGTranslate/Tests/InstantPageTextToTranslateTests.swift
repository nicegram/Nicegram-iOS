import TelegramCore
import XCTest
@testable import NGTranslate

final class InstantPageTextToTranslateTests: XCTestCase {
    func testAHeadingAndAListKeepTheirLines() {
        let text = self.text(of: [
            .heading(text: .plain("Plan"), level: 1),
            .paragraph(.concat([.plain("For "), .bold(.plain("today"))])),
            self.list(
                [.text(.plain("Tea"), nil, nil), .text(.plain("Bread"), nil, nil)],
                ordered: false
            ),
            self.list(
                [.text(.plain("First"), nil, nil), .blocks([.paragraph(.plain("Second"))], nil, nil)],
                ordered: true
            ),
        ])

        XCTAssertEqual(text, "Plan\nFor today\n• Tea\n• Bread\n1. First\n2. Second")
    }

    // The bubble shows the list's own numbers and check marks, so the translation shows the same ones.
    func testAListKeepsItsOwnNumbersAndCheckMarks() {
        let text = self.text(of: [
            self.list(
                [.text(.plain("Fifth"), "5", nil), .text(.plain("Seventh"), "7", nil)],
                ordered: true
            ),
            self.list(
                [.text(.plain("Done"), nil, true), .text(.plain("Not done"), nil, false)],
                ordered: false
            ),
        ])

        XCTAssertEqual(text, "5. Fifth\n7. Seventh\n☑ Done\n☐ Not done")
    }

    func testAQuoteASpoilerSectionAndATableAreNotLost() {
        let row = InstantPageTableRow(cells: ["Name", "Price"].map {
            InstantPageTableCell(
                text: .plain($0),
                header: true,
                alignment: .left,
                verticalAlignment: .top,
                colspan: 1,
                rowspan: 1
            )
        })
        let text = self.text(of: [
            .blockQuote(
                blocks: [.paragraph(.plain("Quote"))],
                caption: .plain("Author"),
                collapsed: true
            ),
            .details(
                title: .plain("More"),
                blocks: [.paragraph(.plain("Hidden"))],
                expanded: false
            ),
            .table(
                title: .empty,
                rows: [row],
                bordered: true,
                striped: false,
                compact: false
            ),
        ])

        XCTAssertEqual(text, "Quote\nAuthor\nMore\nHidden\nName | Price")
    }

    func testTheCaptionOfAMapIsNotLost() {
        let map = InstantPageBlock.map(
            latitude: 0.0,
            longitude: 0.0,
            zoom: 1,
            dimensions: PixelDimensions(width: 1, height: 1),
            caption: InstantPageCaption(text: .plain("Meeting point"), credit: .empty)
        )

        XCTAssertEqual(self.text(of: [map]), "Meeting point")
    }

    // An empty text hides the button, so a page with nothing to translate must give one.
    func testAPageWithoutWordsHasNoText() {
        let text = self.text(of: [
            .divider,
            .paragraph(.plain(" \n")),
            self.list([.unknown], ordered: true),
        ])

        XCTAssertEqual(text, "")
    }
}

private extension InstantPageTextToTranslateTests {
    func list(
        _ items: [InstantPageListItem],
        ordered: Bool
    ) -> InstantPageBlock {
        .list(items: items, ordered: ordered)
    }

    func text(of blocks: [InstantPageBlock]) -> String {
        InstantPage(
            blocks: blocks,
            media: [:],
            isComplete: true,
            rtl: false,
            url: "",
            views: nil
        )
        .textToTranslate()
    }
}
