import XCTest

/// QA 에서 나온 버그가 다시 생기지 않는지 본다. 작품을 새로 만들므로 시뮬레이터에서 돌린다.
final class RegressionTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// 따라 그리기 첫 세트를 연 그림판.
    private func openTracing() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                                "-flipbooksOpen", "YES", "-hasSeenOnboarding", "YES"]
        app.launch()
        let home = app.buttons["홈으로"]
        if home.waitForExistence(timeout: 5) { home.tap() }
        XCTAssertTrue(app.buttons["따라 그리기 1"].waitForExistence(timeout: 10))
        app.buttons["따라 그리기 1"].tap()
        XCTAssertTrue(app.buttons["사진 앱에 저장"].waitForExistence(timeout: 10))
        return app
    }

    /// 시스템 권한 창에서 '허용 안 함'을 고른다. 이미 거절한 기기면 창이 안 뜬다.
    private func deny() {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 5) else { return }
        for name in ["허용 안 함", "Don’t Allow", "Don't Allow"] where alert.buttons[name].exists {
            return alert.buttons[name].firstMatch.tap()
        }
        XCTFail("허용 안 함 단추를 못 찾았다: \(alert.debugDescription)")
    }

    /// 도구 막대의 단추가 하나도 화면 밖으로 나가지 않는다.
    func testToolbarStaysOnScreen() {
        let app = openTracing()
        let screen = app.windows.firstMatch.frame
        let names = ["홈으로", "붓", "옮기기", "지우개", "가는 붓", "보통 붓", "굵은 붓", "이 장 모두 지우기",
                     "목소리 녹음", "재생", "사진 앱에 저장", "하트 도장", "빨강", "검정"]
        for name in names {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.exists, "\(name) 단추가 없다")
            XCTAssertTrue(screen.contains(button.frame), "\(name) 이 화면 밖으로 나갔다: \(button.frame)")
        }
        for button in app.buttons.allElementsBoundByIndex where button.label.hasSuffix("도장") {
            XCTAssertTrue(screen.contains(button.frame), "\(button.label) 이 화면 밖으로 나갔다: \(button.frame)")
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "toolbar"; shot.lifetime = .keepAlways; add(shot)
    }

    /// 사진 저장 · 녹음 권한을 거절하면 설정으로 가는 길을 알려 준다.
    func testDeniedPermissionShowsTheWayToSettings() {
        let app = openTracing()
        for name in ["사진 앱에 저장", "목소리 녹음"] {
            app.buttons[name].tap()
            deny()
            let notice = app.alerts["어른에게 보여 주세요"]
            XCTAssertTrue(notice.waitForExistence(timeout: 60), "\(name): 거절했는데 아무 안내가 없다")
            XCTAssertTrue(notice.buttons["설정 열기"].exists)
            notice.buttons["닫기"].tap()
        }
    }
}
