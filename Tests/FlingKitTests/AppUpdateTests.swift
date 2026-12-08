import XCTest
@testable import FlingKit

private struct StubFeed: UpdateFeed {
    var version: String?
    var fails = false
    func latestVersion() async throws -> String? {
        if fails { throw URLError(.notConnectedToInternet) }
        return version
    }
}

final class AppUpdateTests: XCTestCase {

    func test_versions_compare_numerically() {
        XCTAssertLessThan(AppVersion("1.1.0")!, AppVersion("1.2")!)
        XCTAssertLessThan(AppVersion("1.9")!, AppVersion("1.10")!)
        XCTAssertEqual(AppVersion("1.1"), AppVersion("1.1.0"))
        XCTAssertNil(AppVersion("1.x"))
        XCTAssertNil(AppVersion(""))
    }

    func test_only_a_newer_remote_version_is_offered() {
        XCTAssertEqual(AppUpdate.newerVersion(remote: "1.2.0", installed: "1.1.0"), "1.2.0")
        XCTAssertNil(AppUpdate.newerVersion(remote: "1.1.0", installed: "1.1.0"))
        XCTAssertNil(AppUpdate.newerVersion(remote: "1.0", installed: "1.1.0"))
        XCTAssertNil(AppUpdate.newerVersion(remote: "garbage", installed: "1.1.0"))
        XCTAssertNil(AppUpdate.newerVersion(remote: "1.2.0", installed: nil))
    }

    func test_check_is_due_once_a_day() {
        let now = Date()
        XCTAssertTrue(AppUpdate.isDue(lastCheck: nil, now: now))
        XCTAssertFalse(AppUpdate.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(AppUpdate.isDue(lastCheck: now.addingTimeInterval(-AppUpdate.checkInterval), now: now))
        XCTAssertTrue(AppUpdate.isDue(lastCheck: now.addingTimeInterval(3600), now: now))   // clock moved back
    }

    func test_version_is_read_from_info_plist() throws {
        let plist = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": "1.2.0"], format: .xml, options: 0)
        XCTAssertEqual(AppUpdate.version(fromInfoPlist: plist), "1.2.0")
        XCTAssertNil(AppUpdate.version(fromInfoPlist: Data("not a plist".utf8)))
    }

    func test_installer_is_the_readme_one_liner_script() throws {
        let runner = FakeRunner()
        _ = try AppUpdate.runInstaller(runner: runner)
        XCTAssertEqual(runner.calls.first?.exe, "/bin/bash")
        XCTAssertEqual(runner.calls.first?.args.last, AppUpdate.installerURL)
        XCTAssertTrue(AppUpdate.installerURL.hasSuffix("/main/Scripts/get-fling.sh"))
    }
}

@MainActor
final class AppStateUpdateTests: XCTestCase {

    private let suite = "fling-update-tests-\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    override func tearDownWithError() throws {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func makeState(feed: UpdateFeed, runner: FakeRunner = FakeRunner()) -> AppState {
        AppState(catt: nil, browsers: BrowserReader(runner: FakeRunner()), deviceMemory: nil,
                 updateFeed: feed, updateDefaults: defaults, installedVersion: "1.1.0",
                 updateRunner: runner)
    }

    func test_newer_release_is_offered_and_checked_once_a_day() async {
        let state = makeState(feed: StubFeed(version: "1.2.0"))
        let now = Date()
        await state.checkForUpdate(now: now)
        XCTAssertEqual(state.availableUpdate, "1.2.0")

        state.applyAvailableUpdate(nil)
        await state.checkForUpdate(now: now.addingTimeInterval(60))
        XCTAssertNil(state.availableUpdate, "a second check within a day must not contact GitHub")
    }

    func test_failed_check_stays_silent_and_retries_later() async {
        let state = makeState(feed: StubFeed(fails: true))
        await state.checkForUpdate()
        XCTAssertNil(state.availableUpdate)
        XCTAssertNil(state.lastError)
        XCTAssertNil(defaults.object(forKey: "lastUpdateCheck"))
    }

    func test_turning_checks_off_hides_the_notice_and_stops_checking() async {
        let state = makeState(feed: StubFeed(version: "1.2.0"))
        state.applyAvailableUpdate("1.2.0")
        state.checksForUpdates = false
        XCTAssertNil(state.availableUpdate)
        await state.checkForUpdate()
        XCTAssertNil(state.availableUpdate)
        XCTAssertFalse(makeState(feed: StubFeed(version: "1.2.0")).checksForUpdates)
    }

    func test_failed_install_says_so() async {
        let runner = FakeRunner()
        runner.stubbedExitCode = 6
        let state = makeState(feed: StubFeed(version: "1.2.0"), runner: runner)
        await state.installUpdate()
        XCTAssertEqual(state.lastError, AppState.updateFailed)
        XCTAssertFalse(state.updating)
    }

    func test_no_feed_means_no_check() async {
        let state = AppState(catt: nil, browsers: BrowserReader(runner: FakeRunner()), deviceMemory: nil)
        await state.checkForUpdate()
        XCTAssertNil(state.availableUpdate)
    }
}
