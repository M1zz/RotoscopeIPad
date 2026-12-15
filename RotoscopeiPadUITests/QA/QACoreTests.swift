import XCTest

/// 스토어가 약속한 핵심 기능과 저장을 실제 화면에서 끝까지 따라간다. (한국어 고정)
/// 각 시험은 앱을 새로 깐 상태에서 돈다(scripts 대신 QA 실행기가 시험마다 앱을 지운다).
final class QACoreTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func fail(_ app: XCUIApplication, _ name: String) { QA.snap(self, app, "FAIL_" + name) }

    /// 빈 종이에 그린 그림이 홈에 작품으로 남고, 앱을 강제로 끄고 켜도 그림이 그대로다.
    func test01_BlankSketchbookSurvivesRelaunch() {
        let app = QA.launch()
        let before = QA.artworkCount(app)
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        app.buttons["굵은 붓"].tap()
        let ink0 = QA.inkRatio(app)
        QA.scribble(app)
        let ink1 = QA.inkRatio(app)
        XCTAssertGreaterThan(ink1, ink0 + 0.003, "줄을 그었는데 그림판에 선이 안 보인다")
        QA.goHome(app)
        XCTAssertEqual(QA.artworkCount(app), before + 1, "그린 작품이 홈에 없다")
        QA.relaunch(app)
        XCTAssertEqual(QA.artworkCount(app), before + 1, "다시 켠 홈에 작품이 없다")
        app.buttons["내 작품"].firstMatch.tap(); sleep(2)
        let ink2 = QA.inkRatio(app)
        print("INK blank", ink0, ink1, ink2)
        XCTAssertGreaterThan(ink2, ink0 + (ink1 - ink0) * 0.5, "다시 연 작품에 그린 선이 없다")
        if ink2 <= ink0 + (ink1 - ink0) * 0.5 { fail(app, "blankRelaunch") }
    }

    /// 따라 그리기: 두 장을 그리고 재생하면 움직이고, 다시 켜도 두 장이 남아 있다.
    func test02_TracingFlipbookPlaysAndSurvives() {
        let app = QA.launch()
        QA.setAnimationMode(app, on: true)
        XCTAssertTrue(app.buttons["따라 그리기 1"].waitForExistence(timeout: 5), "따라 그리기가 홈에 없다")
        app.buttons["따라 그리기 1"].tap(); sleep(3)
        app.buttons["굵은 붓"].tap()
        let slider = app.sliders["장 넘기기"]
        XCTAssertTrue(slider.exists)
        print("SLIDER0", slider.value as Any)
        QA.scribble(app, -0.05)
        let p1 = QA.inkRatio(app)
        app.buttons["다음 그림 그리기"].tap(); sleep(2)
        print("SLIDER1", slider.value as Any)
        XCTAssertTrue((slider.value as? String ?? "").hasPrefix("2"), "다음 장으로 넘어가지 않았다: \(slider.value ?? "")")
        let p2empty = QA.inkRatio(app)
        QA.scribble(app, 0.05)
        let p2 = QA.inkRatio(app)
        print("INK trace", p1, p2empty, p2)
        XCTAssertGreaterThan(p2, p2empty + 0.003)
        // 재생: 화면이 시간에 따라 바뀌어야 한다.
        app.buttons["재생"].tap(); sleep(1)
        var samples: [Double] = []
        for _ in 0..<6 { samples.append(QA.inkRatio(app)); usleep(250_000) }
        print("PLAY samples", samples)
        QA.snap(self, app, "playing")
        XCTAssertGreaterThan((samples.max() ?? 0) - (samples.min() ?? 0), 0.001, "재생을 눌렀는데 그림이 움직이지 않는다")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(2)
        QA.goHome(app)
        QA.relaunch(app)
        let art = app.buttons["내 작품"].firstMatch
        if !art.isHittable { app.swipeUp(); sleep(1) }
        XCTAssertTrue(art.exists, "다시 켠 홈에 따라 그린 작품이 없다")
        art.tap(); sleep(3)
        let s = app.sliders.firstMatch
        print("REOPEN slider", s.value as Any)
        QA.dismissTip(app)
        s.adjust(toNormalizedSliderPosition: 0); sleep(2)
        print("REOPEN slider after", s.value as Any)
        let r1 = QA.inkRatio(app)
        print("REOPEN ink", r1)
        QA.snap(self, app, "reopenTrace")
        XCTAssertGreaterThan(r1, 0.003, "다시 연 작품에 그림이 없다")
    }

    /// 무료는 작품 3개까지. 4번째를 만들려 하면 막혀야 하고, 작품 수는 3 이다.
    func test03_FreeArtworkLimitIsThree() {
        let app = QA.launch()
        for i in 0..<3 {
            app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
            QA.scribble(app); QA.goHome(app)
            XCTAssertEqual(QA.artworkCount(app), i + 1)
        }
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        QA.snap(self, app, "fourthArtwork")
        let blocked = app.staticTexts["어른에게 보여 주세요"].exists || !app.buttons["house.fill"].exists
        QA.goHome(app)
        if app.buttons["xmark.circle.fill"].exists { app.buttons["xmark.circle.fill"].tap(); sleep(1) }
        XCTAssertTrue(blocked, "무료인데 4번째 작품이 그대로 만들어졌다")
        XCTAssertLessThanOrEqual(QA.artworkCount(app), 3, "무료인데 작품이 3개보다 많다")
    }

    /// 잠긴 따라 그리기는 어른 확인 문제를 지나야 결제 화면이 열린다. (결제는 누르지 않는다)
    func test04_LockedSetShowsGateThenPaywall() {
        let app = QA.launch()
        QA.setAnimationMode(app, on: true)
        let b = app.buttons["따라 그리기 3"]
        XCTAssertEqual(b.value as? String, "잠김")
        b.tap(); sleep(2)
        XCTAssertTrue(app.staticTexts["어른에게 보여 주세요"].exists, "잠긴 세트인데 어른 확인이 안 뜬다")
        QA.solveParentGate(app); sleep(2)
        QA.snap(self, app, "paywall")
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        print("PAYWALL", texts)
        XCTAssertTrue(texts.contains("평생") || texts.contains("₩") || texts.contains("원"), "결제 화면이 열리지 않았다")
    }

    /// 작품을 지우면 홈에서 사라지고, 다시 켜도 없으며, 휴지통에 남는다.
    func test05_DeleteArtworkSurvivesRelaunch() {
        let app = QA.launch()
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        QA.scribble(app); QA.goHome(app)
        XCTAssertEqual(QA.artworkCount(app), 1)
        app.buttons["내 작품"].firstMatch.press(forDuration: 1.5); sleep(1)
        app.buttons["trash"].tap(); sleep(2)
        if app.alerts.count > 0 { QA.snap(self, app, "deleteConfirm"); app.alerts.buttons.allElementsBoundByIndex.last?.tap(); sleep(1) }
        XCTAssertEqual(QA.artworkCount(app), 0, "지운 작품이 홈에 남아 있다")
        QA.relaunch(app)
        XCTAssertEqual(QA.artworkCount(app), 0, "지운 작품이 다시 켜니 돌아왔다")
        QA.openSettings(app)
        let trash = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '휴지통'")).firstMatch
        if !trash.isHittable { app.swipeUp(); sleep(1) }
        print("TRASH", trash.label)
        XCTAssertEqual(trash.label, "휴지통, 1", "지운 작품이 휴지통에 없다")
        trash.tap(); sleep(2)
        QA.snap(self, app, "trashList")
    }

    /// 도장을 찍으면 그림판에 나타나고, '이 장 모두 지우기' 로 다 지워진다.
    func test06_StampThenClearPage() {
        let app = QA.launch()
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        let ink0 = QA.inkRatio(app)
        app.buttons["하트 도장"].tap(); sleep(1)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap(); sleep(1)
        let ink1 = QA.inkRatio(app)
        print("INK stamp", ink0, ink1)
        XCTAssertGreaterThan(ink1, ink0 + 0.002, "도장을 찍었는데 그림판에 안 나타난다")
        if ink1 <= ink0 + 0.002 { fail(app, "stamp") }
        app.buttons["trash.fill"].tap(); sleep(1)
        // 확인 창: 지우기(circle) · 닫기(xmark)
        XCTAssertTrue(app.buttons["circle"].waitForExistence(timeout: 3), "지우기 확인 창이 안 뜬다")
        app.buttons["circle"].tap(); sleep(1)
        let ink2 = QA.inkRatio(app)
        print("INK clear", ink2)
        XCTAssertLessThan(ink2, ink0 + (ink1 - ink0) * 0.3, "이 장 모두 지우기를 눌렀는데 그림이 남았다")
    }

    /// 지우개로 문지르면 그은 선이 줄어든다.
    func test07_Eraser() {
        let app = QA.launch()
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        app.buttons["굵은 붓"].tap()
        QA.scribble(app)
        let ink1 = QA.inkRatio(app)
        app.buttons["eraser.fill"].tap(); sleep(1)
        app.buttons["굵은 붓"].tap()
        for k in stride(from: -0.04, through: 0.24, by: 0.02) {
            let w = app.windows.firstMatch
            w.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.45 + k)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.45 + k)))
        }
        sleep(1)
        let ink2 = QA.inkRatio(app)
        print("INK eraser", ink1, ink2)
        XCTAssertLessThan(ink2, ink1 * 0.6, "지우개로 문질렀는데 선이 그대로다")
    }

    /// 설정의 '움직이는 그림 만들기' 는 앱을 다시 켜도 남는다(켬 · 끔 모두).
    func test08_SettingSurvivesRelaunch() {
        let app = QA.launch()
        XCTAssertFalse(app.buttons["따라 그리기 1"].exists)
        QA.setAnimationMode(app, on: true)
        QA.relaunch(app)
        XCTAssertTrue(app.buttons["따라 그리기 1"].waitForExistence(timeout: 5), "켠 설정이 다시 켜니 꺼졌다")
        QA.setAnimationMode(app, on: false)
        QA.relaunch(app)
        XCTAssertFalse(app.buttons["따라 그리기 1"].exists, "끈 설정이 다시 켜니 켜졌다")
    }

    /// 처음 깐 사용자가 홈에서 스토어가 약속한 따라 그리기 · 동영상 불러오기를 바로 볼 수 있다.
    func test09_FreshInstallShowsPromisedFeatures() {
        let app = QA.launch()
        QA.snap(self, app, "freshHome")
        XCTAssertTrue(app.buttons["따라 그리기 1"].exists, "처음 깐 홈에 따라 그리기가 없다(설정 > 움직이는 그림 만들기 가 꺼져 있음)")
        XCTAssertTrue(app.buttons["사진에서 동영상 가져오기"].exists, "처음 깐 홈에 동영상 불러오기가 없다")
    }

    /// 그림판에 되돌리기가 있다(스토어: '지우개와 되돌리기').
    func test10_UndoExists() {
        let app = QA.launch()
        app.buttons["빈 종이 스케치북 만들기"].tap(); sleep(2)
        QA.scribble(app)
        let undo = app.buttons.matching(NSPredicate(format: "label CONTAINS '되돌리' OR identifier CONTAINS 'uturn'")).firstMatch
        if !undo.exists { QA.snap(self, app, "noUndo") }
        XCTAssertTrue(undo.exists, "그림판에 되돌리기 버튼이 없다")
        guard undo.exists else { return }
        let ink1 = QA.inkRatio(app); undo.tap(); sleep(1)
        XCTAssertLessThan(QA.inkRatio(app), ink1)
    }
}
