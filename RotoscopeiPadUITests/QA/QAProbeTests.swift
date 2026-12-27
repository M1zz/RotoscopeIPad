import XCTest

/// 사람 손이 필요한 기능(녹음 · 사진 저장 · 동영상 불러오기 · 찍기)이 눌렀을 때 반응하는지, 거절했을 때 안내하는지까지만 본다.
final class QAProbeTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// 권한을 거절하면 '어른에게 보여 주세요' 안내가 뜨고, 닫으면 그림판으로 돌아온다.
    private func denyAndExpectNotice(_ app: XCUIApplication, _ what: String) {
        XCTAssertTrue(QA.denyPermission(springboard), "\(what): 시스템 권한 창이 안 떴다")
        let notice = app.alerts["어른에게 보여 주세요"]
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "\(what): 거절했는데 아무 안내가 없다")
        QA.snap(self, app, "denied_\(what)", dump: false)
        guard notice.exists else { return }
        XCTAssertTrue(notice.buttons["설정 열기"].exists, "\(what): 설정으로 가는 길이 없다")
        notice.buttons["닫기"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testSaveMicVideoButtonsRespond() {
        let target = XCUIApplication()
        target.resetAuthorizationStatus(for: .photos)
        target.resetAuthorizationStatus(for: .microphone)
        let app = QA.launch()
        QA.openCanvas(app, "따라 그리기 1")
        app.buttons["굵은 붓"].tap(); QA.scribble(app)
        app.buttons["square.and.arrow.down.fill"].tap()
        denyAndExpectNotice(app, "사진 저장")
        app.buttons["mic.fill"].tap()
        denyAndExpectNotice(app, "녹음")
        QA.goHome(app)
        for name in ["사진에서 동영상 가져오기", "동영상 링크 열기"] {
            QA.tapHome(app, name); sleep(3)
            QA.snap(self, app, "open_\(name)")
            XCTAssertEqual(app.state, .runningForeground, "\(name) 를 누르니 앱이 죽었다")
            XCTAssertFalse(QA.isHome(app), "\(name) 를 눌렀는데 아무 화면도 안 열린다")
            // 닫기
            for id in ["xmark.circle.fill", "xmark"] where app.buttons[id].exists { app.buttons[id].firstMatch.tap(); sleep(1) }
            if !QA.isHome(app), app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
            QA.closeSettings(app)
            XCTAssertTrue(QA.isHome(app), "\(name) 화면에서 홈으로 돌아올 길이 없다")
        }
    }
}

/// 권한을 허용하고 끝까지 저장한다. 시뮬레이터의 사진 앱에만 남으므로 실기기에서는 건너뛴다.
final class QASaveTests: XCTestCase {
    /// 시뮬레이터 사진 보관함에 든 동영상 파일.
    private static func savedMovies() -> [String] {
        let root = (ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] ?? "") + "/Media/DCIM"
        return (FileManager.default.enumerator(atPath: root)?.allObjects as? [String] ?? []).filter { ["mp4", "mov"].contains(($0 as NSString).pathExtension.lowercased()) }
    }

    func testAllowedSaveFinishes() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("사용자의 실제 사진 앱을 건드리지 않는다")
        #endif
        XCUIApplication().resetAuthorizationStatus(for: .photos)
        // 허용한 채로 끝내면 권한 거절을 보는 다른 시험이 창을 못 본다.
        addTeardownBlock { @MainActor in XCUIApplication().resetAuthorizationStatus(for: .photos) }
        let app = QA.launch()
        QA.openCanvas(app, "따라 그리기 1")
        app.buttons["굵은 붓"].tap(); QA.scribble(app)
        let before = Self.savedMovies()
        app.buttons["square.and.arrow.down.fill"].tap()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "사진 권한 창이 안 떴다")
        print("PHOTO ALERT", alert.buttons.allElementsBoundByIndex.map(\.label))
        for name in ["허용", "전체 접근 허용", "Allow", "Allow Full Access"] where alert.buttons[name].exists { alert.buttons[name].firstMatch.tap(); break }
        // 저장이 끝났다는 표시가 잠깐 떴다 사라질 수 있어 쉬지 않고 찍는다.
        var cues = Set<String>()
        let end = Date().addingTimeInterval(40)
        while Date() < end, Self.savedMovies().count <= before.count {
            cues.formUnion(app.staticTexts.allElementsBoundByIndex.map(\.label) + app.images.allElementsBoundByIndex.map(\.identifier))
        }
        for i in 0..<4 {
            cues.formUnion(app.staticTexts.allElementsBoundByIndex.map(\.label) + app.images.allElementsBoundByIndex.map(\.identifier))
            QA.snap(self, app, "saved\(i)", dump: i == 0)
        }
        print("SAVE cues", cues.sorted(), "movies", before.count, "→", Self.savedMovies().count)
        XCTAssertEqual(Self.savedMovies().count, before.count + 1, "저장을 허용했는데 사진 앱에 동영상이 늘지 않았다")
        XCTAssertEqual(app.state, .runningForeground)
    }
}

final class QACameraProbeTests: XCTestCase {
    /// 동영상을 찍을 수 있는 기기에만 칸이 있다. 카메라를 거절하면 안내가 뜨고 앱은 죽지 않는다.
    func testCameraButton() throws {
        XCUIApplication().resetAuthorizationStatus(for: .camera)
        let app = QA.launch()
        let camera = QA.reveal(app, app.buttons["동영상 찍기"])
        try XCTSkipUnless(camera.exists, "동영상을 찍을 수 없는 기기라 칸이 없다 — 사람이 실기기에서 본다")
        camera.tap()
        XCTAssertTrue(QA.denyPermission(XCUIApplication(bundleIdentifier: "com.apple.springboard")), "카메라 권한 창이 안 떴다")
        XCTAssertTrue(app.alerts["어른에게 보여 주세요"].waitForExistence(timeout: 10), "거절했는데 안내가 없다")
        XCTAssertEqual(app.state, .runningForeground, "동영상 찍기를 누르니 앱이 죽었다")
    }
}
