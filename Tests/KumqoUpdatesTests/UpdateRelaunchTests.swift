import XCTest
@testable import KumqoUpdates

final class UpdateRelaunchTests: XCTestCase {
    func testBusyConversionDefersRestartAndResumesOnlyOnceWhenIdle() async {
        await MainActor.run {
            let updater = AppUpdater()
            var restarts = 0
            updater.setBusy(true)
            XCTAssertTrue(updater.postponeRelaunchIfBusy { restarts += 1 })
            XCTAssertTrue(updater.waitingForCurrentTask)
            XCTAssertEqual(restarts, 0)
            updater.setBusy(true)
            XCTAssertEqual(restarts, 0)
            updater.setBusy(false)
            XCTAssertEqual(restarts, 1)
            XCTAssertFalse(updater.waitingForCurrentTask)
            updater.setBusy(false)
            XCTAssertEqual(restarts, 1)
        }
    }

    func testIdleAppLetsSparkleContinueWithoutCallingItsHandlerTwice() async {
        await MainActor.run {
            let updater = AppUpdater()
            var restarts = 0
            XCTAssertFalse(updater.postponeRelaunchIfBusy { restarts += 1 })
            XCTAssertFalse(updater.waitingForCurrentTask)
            updater.setBusy(false)
            XCTAssertEqual(restarts, 0)
        }
    }

    func testEndedUpdateSessionCannotRestartAfterAConversionFinishes() async {
        await MainActor.run {
            let updater = AppUpdater()
            var restarts = 0
            updater.setBusy(true)
            XCTAssertTrue(updater.postponeRelaunchIfBusy { restarts += 1 })
            updater.standardUserDriverWillFinishUpdateSession()
            updater.setBusy(false)
            XCTAssertEqual(restarts, 0)
            XCTAssertFalse(updater.waitingForCurrentTask)
        }
    }

    func testDownloadedUpdateWaitsForTheUserAndForRunningWork() async {
        await MainActor.run {
            let updater = AppUpdater()
            var restarts = 0
            XCTAssertFalse(updater.canUpdate)
            updater.holdReadyUpdate(version: "2.0.0") { restarts += 1 }
            updater.standardUserDriverWillFinishUpdateSession()
            XCTAssertEqual(updater.availableVersion, "2.0.0", "The offer stays until the restart")
            XCTAssertTrue(updater.canUpdate); XCTAssertEqual(restarts, 0)
            updater.setBusy(true)
            XCTAssertFalse(updater.canUpdate)
            updater.checkForUpdates()
            XCTAssertEqual(restarts, 0); XCTAssertTrue(updater.waitingForCurrentTask)
            updater.setBusy(false)
            XCTAssertEqual(restarts, 1)
        }
    }

    func testOnlyABuildWithAFeedAndAKeyHasAChannel() {
        var info: [String: Any] = ["SURequireSignedFeed": true, "SUVerifyUpdateBeforeExtraction": true]
        XCTAssertFalse(AppUpdater.hasChannel(info))
        info["SUFeedURL"] = "https://github.com/example/app/releases/latest/download/appcast.xml"
        XCTAssertFalse(AppUpdater.hasChannel(info))
        info["SUPublicEDKey"] = Data(repeating: 1, count: 32).base64EncodedString()
        XCTAssertTrue(AppUpdater.hasChannel(info))
    }
}
