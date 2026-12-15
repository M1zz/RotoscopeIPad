import XCTest

/// 사람 손이 필요한 기능(녹음 · 사진 저장 · 동영상 불러오기 · 같이 그리기)이 눌렀을 때 반응하는지까지만 본다.
final class QAProbeTests: XCTestCase {
    func testSaveMicVideoButtonsRespond() {
        let app = QA.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        QA.setAnimationMode(app, on: true)
        app.buttons["따라 그리기 1"].tap(); sleep(3)
        app.buttons["굵은 붓"].tap(); QA.scribble(app)
        // 사진 앱에 저장
        app.buttons["square.and.arrow.down.fill"].tap(); sleep(3)
        QA.snap(self, app, "afterSave")
        print("SB_SAVE", springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch.label : "-")
        if springboard.alerts.firstMatch.exists { QA.snap(self, springboard, "saveAlert"); springboard.alerts.buttons.firstMatch.tap(); sleep(1) }
        sleep(10)
        QA.snap(self, app, "afterSave10")
        XCTAssertEqual(app.state, .runningForeground)
        QA.goHome(app)
        // 녹음
        if app.buttons["내 작품"].firstMatch.exists { app.buttons["내 작품"].firstMatch.tap(); sleep(3) }
        QA.dismissTip(app)
        app.buttons["mic.fill"].tap(); sleep(2)
        print("SB_MIC", springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch.label : "-")
        QA.snap(self, app, "afterMic")
        if springboard.alerts.firstMatch.exists { QA.snap(self, springboard, "micAlert"); springboard.alerts.buttons.firstMatch.tap(); sleep(1) }
        QA.snap(self, app, "afterMic2")
        XCTAssertEqual(app.state, .runningForeground)
        QA.goHome(app)
        for name in ["사진에서 동영상 가져오기", "동영상 링크 열기", "동영상 찍기"] {
            app.buttons[name].tap(); sleep(3)
            print("SB_\(name)", springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch.label : "-")
            QA.snap(self, app, "open_\(name)")
            if springboard.alerts.firstMatch.exists { springboard.alerts.buttons.firstMatch.tap(); sleep(1) }
            XCTAssertEqual(app.state, .runningForeground, "\(name) 를 누르니 앱이 죽었다")
            // 닫기
            for id in ["xmark.circle.fill", "xmark"] where app.buttons[id].exists { app.buttons[id].firstMatch.tap(); sleep(1) }
            if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
            if !app.buttons["gearshape"].exists { app.swipeDown(velocity: .fast); sleep(1) }
            QA.goHome(app)
            XCTAssertTrue(app.buttons["gearshape"].waitForExistence(timeout: 3), "\(name) 화면에서 홈으로 돌아올 길이 없다")
        }
    }
}

final class QACameraProbeTests: XCTestCase {
    func testCameraButton() {
        let app = QA.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        QA.setAnimationMode(app, on: true)
        app.buttons["동영상 찍기"].tap()
        for i in 0..<4 {
            sleep(2)
            print("CAM\(i) sb-alert:", springboard.alerts.firstMatch.exists ? springboard.alerts.firstMatch.label : "-", "home:", app.buttons["gearshape"].isHittable)
            QA.snap(self, app, "cam\(i)", dump: i == 3)
        }
        if springboard.alerts.firstMatch.exists { QA.snap(self, springboard, "camAlert") }
    }
}
