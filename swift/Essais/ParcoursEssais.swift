import XCTest

final class ParcoursEssais: XCTestCase {
    @MainActor func testOuverture() {
        let a = XCUIApplication()
        a.launchEnvironment["VELVO_REMISE"] = "1"
        a.launch()
        XCTAssertTrue(a.staticTexts["Velvo"].waitForExistence(timeout: 20))
    }
}
