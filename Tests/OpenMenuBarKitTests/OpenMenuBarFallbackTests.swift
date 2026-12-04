import XCTest
@testable import OpenMenuBarKit

final class OpenMenuBarFallbackTests: XCTestCase {
    private func make(installed: Bool = true) -> OpenMenuBarFallback {
        let fallback = OpenMenuBarFallback()
        fallback.grace = 0.05
        fallback.hostInstalled = { installed }
        return fallback
    }

    private func waitGrace() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    }

    func testMenuBarAlwaysShows() {
        let fallback = make()
        fallback.update(mode: .menuBar, isConnected: true, isHostRefusing: false)
        XCTAssertTrue(fallback.shows)
    }

    func testConnectedHides() {
        for mode in [OpenMenuBarMode.automatic, .openMenuBar] {
            let fallback = make()
            fallback.update(mode: mode, isConnected: true, isHostRefusing: false)
            XCTAssertFalse(fallback.shows)
        }
    }

    func testAutomaticShowsRightAwayWhenFirstSearchFails() {
        let fallback = make()
        fallback.update(mode: .automatic, isConnected: false, isHostRefusing: false)
        XCTAssertFalse(fallback.shows)
        fallback.searchFailed()
        XCTAssertTrue(fallback.shows)
    }

    func testAutomaticWaitsGraceAfterDisconnect() {
        let fallback = make()
        fallback.update(mode: .automatic, isConnected: true, isHostRefusing: false)
        fallback.update(mode: .automatic, isConnected: false, isHostRefusing: false)
        fallback.searchFailed()
        XCTAssertFalse(fallback.shows, "a host restart shouldn't flash the menu bar icon")
        waitGrace()
        XCTAssertTrue(fallback.shows)
    }

    func testReconnectWithinGraceKeepsIconHidden() {
        let fallback = make()
        fallback.update(mode: .automatic, isConnected: true, isHostRefusing: false)
        fallback.update(mode: .automatic, isConnected: false, isHostRefusing: false)
        fallback.update(mode: .automatic, isConnected: true, isHostRefusing: false)
        waitGrace()
        XCTAssertFalse(fallback.shows)
    }

    func testOpenMenuBarHidesWhenInstalledHostQuits() {
        let fallback = make(installed: true)
        fallback.update(mode: .openMenuBar, isConnected: true, isHostRefusing: false)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: false)
        fallback.searchFailed()
        waitGrace()
        XCTAssertFalse(fallback.shows)
    }

    func testOpenMenuBarShowsWhenAppStartsWithoutHost() {
        let fallback = make(installed: true)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: false)
        XCTAssertFalse(fallback.shows, "wait for the first search so a running host doesn't flash the icon")
        fallback.searchFailed()
        XCTAssertTrue(fallback.shows)
        fallback.update(mode: .openMenuBar, isConnected: true, isHostRefusing: false)
        XCTAssertFalse(fallback.shows)
    }

    func testOpenMenuBarFallsBackWhenHostIsNotInstalled() {
        let fallback = make(installed: false)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: false)
        fallback.searchFailed()
        XCTAssertTrue(fallback.shows)
    }

    func testOpenMenuBarFallsBackWhenHostRefuses() {
        let fallback = make(installed: true)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: true)
        XCTAssertTrue(fallback.shows)
    }

    func testReopeningAppRevealsIconUntilHostReturns() {
        let fallback = make(installed: true)
        fallback.update(mode: .openMenuBar, isConnected: true, isHostRefusing: false)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: false)
        XCTAssertFalse(fallback.shows)
        fallback.userOpenedApp()
        XCTAssertTrue(fallback.shows)
        fallback.update(mode: .openMenuBar, isConnected: true, isHostRefusing: false)
        XCTAssertFalse(fallback.shows)
        fallback.update(mode: .openMenuBar, isConnected: false, isHostRefusing: false)
        XCTAssertFalse(fallback.shows, "the reveal ends once the host is back")
    }

    func testActivationDoesNothingInOtherModes() {
        let fallback = make(installed: true)
        fallback.update(mode: .automatic, isConnected: true, isHostRefusing: false)
        fallback.userOpenedApp()
        XCTAssertFalse(fallback.shows)
    }

    func testOnChangeFiresOnlyOnChanges() {
        let fallback = make()
        var calls: [Bool] = []
        fallback.onChange = { calls.append($0) }
        fallback.update(mode: .menuBar, isConnected: false, isHostRefusing: false)
        fallback.update(mode: .menuBar, isConnected: true, isHostRefusing: false)
        fallback.update(mode: .automatic, isConnected: true, isHostRefusing: false)
        XCTAssertEqual(calls, [true, false])
    }
}
