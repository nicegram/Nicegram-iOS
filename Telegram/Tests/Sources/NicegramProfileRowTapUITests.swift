import XCTest

/// REL-17 sim check (branch sim-check-rel17 only, never shipped): signs up a Telegram test-server account
/// through upstream's `--ui-test` mode and taps the profile rows the fix changed, while the workflow records
/// the simulator. Each phase logs a `[SIMCHECK]` line so the recording and the log can be read together.
final class NicegramProfileRowTapUITests: XCTestCase {
    // 99966 + DC 2 + 1742: the test servers accept the DC digit five times as the code.
    private let countryCode = "999"
    private let localNumber = "6621742"
    private let phoneCode = "22222"

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testProfileRowTaps() throws {
        deleteTestAccount()

        app = XCUIApplication()
        app.launchArguments.append("--ui-test")
        app.launch()
        log("launched")

        signUp()
        dismissInterruptions()
        log("signed in")

        checkUserUsernameRow()
        checkChannelRows()
    }
}

private extension NicegramProfileRowTapUITests {
    // MARK: Account

    func deleteTestAccount() {
        let cleanup = XCUIApplication()
        cleanup.launchArguments += ["--ui-test", "--delete-test-account", "+\(countryCode)\(localNumber)"]
        cleanup.launch()
        let done = cleanup.windows["DeleteAccount.Success"].waitForExistence(timeout: 90)
        log("test account cleanup finished: \(done)")
        cleanup.terminate()
    }

    func signUp() {
        dismissInterruptions()
        let startButton = app.buttons["Auth.Welcome.StartButton"]
        guard startButton.waitForExistence(timeout: 30) else {
            fail("no welcome screen")
            return
        }
        startButton.tap()

        let countryCodeField = app.textFields["Auth.PhoneEntry.CountryCodeField"]
        guard countryCodeField.waitForExistence(timeout: 15) else {
            fail("no phone entry")
            return
        }
        countryCodeField.tap()
        for _ in 0..<10 {
            countryCodeField.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        countryCodeField.typeText(countryCode)

        let phoneNumberField = app.textFields["Auth.PhoneEntry.PhoneNumberField"]
        phoneNumberField.tap()
        phoneNumberField.typeText(localNumber)
        app.buttons["Auth.PhoneEntry.ContinueButton"].tap()

        let confirmButton = app.buttons["Auth.PhoneConfirm.ContinueButton"]
        if confirmButton.waitForExistence(timeout: 10) {
            confirmButton.tap()
        }

        let codeField = app.textFields["Auth.CodeEntry.CodeField"]
        guard codeField.waitForExistence(timeout: 30) else {
            fail("no code entry")
            return
        }
        codeField.typeText(phoneCode)

        let firstNameField = app.textFields["Auth.SetName.FirstNameField"]
        if firstNameField.waitForExistence(timeout: 20) {
            firstNameField.tap()
            firstNameField.typeText("Sim")
            app.textFields["Auth.SetName.LastNameField"].tap()
            app.textFields["Auth.SetName.LastNameField"].typeText("Check")
            app.buttons["Auth.SetName.ContinueButton"].tap()
        }
        sleep(8)
    }

    // MARK: Rows

    /// A bot is a user: its profile has the @username row. BotFather exists on the test servers.
    func checkUserUsernameRow() {
        openProfile(username: "BotFather")
        log("user profile open")

        tapRow(label: "username", phase: "user @username")
        expectToast(phase: "user @username")
        sleep(2)
    }

    func checkChannelRows() {
        guard let channel = openFirstPublicChannel() else {
            fail("no public channel profile reachable")
            return
        }
        log("channel profile open: \(channel)")

        tapRow(label: "id", phase: "channel id")
        expectToast(phase: "channel id")
        sleep(3)

        tapRow(label: "share link", phase: "channel link")
        let copyLink = app.buttons["Copy Link"]
        let shareOpened = copyLink.waitForExistence(timeout: 10)
        log("channel link: share screen opened \(shareOpened)")
        XCTAssertTrue(shareOpened, "link row tap did not open the share screen")
        sleep(3)
        if shareOpened {
            copyLink.tap()
            expectToast(phase: "share screen copy link")
        }
        sleep(2)
    }

    /// The test servers have no fixed public channel, so this tries a few common names.
    func openFirstPublicChannel() -> String? {
        for name in ["telegram", "durov", "botnews", "tdlib", "contest", "news", "test"] {
            openProfile(username: name)
            if app.descendants(matching: .any)["share link"].waitForExistence(timeout: 8) {
                return name
            }
            log("no channel link row for \(name)")
        }
        return nil
    }

    func openProfile(username: String) {
        app.open(URL(string: "tg://resolve?domain=\(username)&profile")!)
        sleep(4)
        dismissInterruptions()
    }

    func tapRow(label: String, phase: String) {
        let row = app.descendants(matching: .any)[label].firstMatch
        guard row.waitForExistence(timeout: 10) else {
            fail("\(phase): no row labelled \(label)")
            return
        }
        log("\(phase): tap")
        row.tap()
    }

    func expectToast(phase: String) {
        let toast = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "copied to clipboard")).firstMatch
        let shown = toast.waitForExistence(timeout: 5)
        log("\(phase): copied toast \(shown) \(shown ? toast.label : "")")
        XCTAssertTrue(shown, "\(phase): no copied toast")
    }

    // MARK: Helpers

    func dismissInterruptions() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Don’t Allow", "Don't Allow", "Allow", "OK"] {
            let button = springboard.buttons[label]
            if button.exists {
                button.tap()
            }
        }
        for label in ["Skip", "Not Now", "Later", "Close", "Got it"] {
            let button = app.buttons[label]
            if button.exists && button.isHittable {
                button.tap()
            }
        }
    }

    func fail(_ message: String) {
        log("FAIL \(message)")
        log("UI TREE\n\(app.debugDescription)")
        XCTFail(message)
    }

    func log(_ message: String) {
        NSLog("[SIMCHECK] %@", message)
    }
}
