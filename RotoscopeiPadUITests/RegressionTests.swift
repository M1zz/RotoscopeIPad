import XCTest

/// QA 에서 나온 버그가 다시 생기지 않는지 본다. 작품을 새로 만들므로 시뮬레이터에서 돌린다.
/// `-UITestFresh` 로 켜면 앱이 작품과 설정을 모두 비우고 새로 깐 것처럼 시작한다(다시 켤 때는 빼야 남는다).
final class RegressionTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// 따라 그리기 첫 세트를 연 그림판.
    private func openTracing() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestFresh", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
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

    /// `pass`: 이용권이 있는 집인지. 앱이 기억해 둔 값이 시험끼리 섞이지 않게 늘 정해서 켠다.
    private func openHome(pass: Bool, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let owned = pass ? "YES" : "NO"
        app.launchArguments += ["-freeTier.legacyChecked", "YES", "-freeTier.legacyUser", owned,
                                "-leeo.paywall.grandfathered.gyvotvkb7spi", owned]
        app.launchArguments += ["-UITestFresh", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-ScreenshotHome",
                                "-flipbooksOpen", "YES", "-hasSeenOnboarding", "YES"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["색칠 놀이 1"].waitForExistence(timeout: 20), "색칠 놀이가 홈에 없다")
        keep(app, "home")
        return app
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    /// 색칠 놀이는 이용권 기능이다: 이용권이 없으면 어른 확인이 먼저 뜬다.
    func testColoringAsksForThePass() {
        let app = openHome(pass: false)
        app.buttons["색칠 놀이 1"].tap()
        XCTAssertFalse(app.otherElements["coloringPage"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["닫기"].exists)
        keep(app, "coloring-locked")
        // 안내 문장과 번호판이 밀어 올리지 않아도 한 화면에 다 보인다.
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(app.staticTexts["보호자 확인: 아래 문제의 답을 눌러 주세요."].frame))
        for key in ["1", "5", "0", "한 칸 지우기", "확인"] {
            XCTAssertTrue(screen.contains(app.buttons[key].firstMatch.frame), "\(key) 단추가 화면 밖으로 나갔다")
        }
    }

    /// 물고기의 여덟 칸을 톡톡 다 칠하면 다음 그림으로 가는 화살표가 나온다.
    func testColoringAWholePicture() {
        // 무료 시절부터 쓴 사람(모두 열림)으로, 아직 아무것도 안 칠한 채 시작한다.
        let app = openHome(pass: true)
        app.buttons["색칠 놀이 1"].tap()
        let page = app.otherElements["coloringPage"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        keep(app, "coloring-blank")
        let unit = min(page.frame.width, page.frame.height) / 100 * 0.96
        let paints = ["빨강", "노랑", "초록", "파랑", "보라", "분홍"]
        let cells: [(Double, Double)] = [(-35, 0), (3, -24), (3, 24), (-15, 0), (3, 0), (18, 8), (39, -21), (28, -37)]
        for (i, cell) in cells.enumerated() {
            XCTAssertFalse(app.buttons["다음 그림"].exists)
            app.buttons[paints[(i * 5 + 1) % 6]].tap()
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: cell.0 * unit, dy: cell.1 * unit)).tap()
            if i == 3 { keep(app, "coloring-half") }
        }
        XCTAssertTrue(app.buttons["다음 그림"].waitForExistence(timeout: 5), "다 칠했는데 화살표가 없다")
        keep(app, "coloring-done")
        app.buttons["다음 그림"].tap()
        XCTAssertTrue(app.buttons["다음 그림"].waitForNonExistence(timeout: 5))
        keep(app, "coloring-next")
        app.buttons["홈으로"].tap()
        XCTAssertTrue(app.buttons["색칠 놀이 1"].waitForExistence(timeout: 5))
        keep(app, "home-colored")
    }

    /// 눕혀도 색칠 화면이 따라 돌고, 여섯 물감과 홈 단추가 모두 화면 안에 있다. (아이폰은 세로만)
    func testColoringTurnsWithTheScreen() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone)
        let app = openHome(pass: true)
        let window = app.windows.firstMatch
        let wide = NSPredicate { _, _ in window.frame.width > window.frame.height }
        let tall = NSPredicate { _, _ in window.frame.width < window.frame.height }
        addTeardownBlock { @MainActor in
            XCUIDevice.shared.orientation = .portrait
            _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: tall, object: nil)], timeout: 10)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        wait(for: [XCTNSPredicateExpectation(predicate: wide, object: nil)], timeout: 15)
        keep(app, "home-landscape")
        app.buttons["색칠 놀이 2"].tap()
        XCTAssertTrue(app.otherElements["coloringPage"].waitForExistence(timeout: 5))
        for name in ["빨강", "노랑", "초록", "파랑", "보라", "분홍", "홈으로"] {
            XCTAssertTrue(window.frame.contains(app.buttons[name].frame), "\(name) 이 화면 밖으로 나갔다")
        }
        keep(app, "coloring-landscape")
        XCUIDevice.shared.orientation = .portrait
        wait(for: [XCTNSPredicateExpectation(predicate: tall, object: nil)], timeout: 15)
        keep(app, "coloring-turned-back")
        app.buttons["홈으로"].tap()
        XCTAssertTrue(app.buttons["색칠 놀이 1"].waitForExistence(timeout: 5))
    }

    /// 미리 써 보기의 새 홈에도 색칠 놀이 줄이 있다.
    func testColoringIsOnTheNewHome() {
        let app = openHome(pass: true, ["-leeo.preview.design.new", "YES"])
        XCTAssertTrue(app.buttons["색칠 놀이 1"].isHittable)
        keep(app, "newhome")
    }

    /// 새 교안을 연 그림판: 밑그림은 흐리고 그린 선은 또렷하다.
    func testTracingPage() {
        let app = openTracing()
        let page = app.windows.firstMatch
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45))
            .press(forDuration: 0.15, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)))
        keep(app, "tracing")
    }

    /// 동영상 찍기는 동영상을 찍을 수 있는 기기에만 있고, 누르면 앱이 죽지 않는다.
    func testCameraNeverCrashes() throws {
        let app = openHome(pass: true)
        let camera = app.buttons["동영상 찍기"]
        try XCTSkipUnless(camera.exists, "동영상을 찍을 수 없는 기기")
        camera.tap()
        sleep(5)
        XCTAssertEqual(app.state, .runningForeground, "동영상 찍기를 누르니 앱이 죽었다")
    }

    /// 카메라를 허용하면 촬영 화면이 홈을 덮고, 못 쓴다는 안내는 뜨지 않는다.
    func testAllowedCameraOpens() throws {
        XCUIApplication().resetAuthorizationStatus(for: .camera)
        let app = openHome(pass: true)
        let camera = app.buttons["동영상 찍기"]
        try XCTSkipUnless(camera.exists, "동영상을 찍을 수 없는 기기")
        camera.tap()
        let allow = springboard.alerts.firstMatch.buttons.matching(NSPredicate(format: "label IN {'허용', 'Allow', 'OK', '확인'}")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "카메라 권한 창이 안 떴다")
        allow.tap()
        XCTAssertTrue(camera.waitForNonExistence(timeout: 10) || !camera.isHittable, "허용했는데 촬영 화면이 안 열렸다")
        XCTAssertFalse(app.alerts["어른에게 보여 주세요"].exists, "허용했는데 못 쓴다고 안내한다")
        XCTAssertEqual(app.state, .runningForeground)
        keep(app, "camera")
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
