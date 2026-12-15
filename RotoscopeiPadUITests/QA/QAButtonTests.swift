import XCTest

/// 주요 화면의 누를 수 있는 것을 하나씩 눌러 반응 없음 · 죽음 · 막다른 화면을 잡는다. (한국어 고정)
/// 결제 확정 · 바깥 링크 · 전체 삭제는 누르지 않는다.
final class QAButtonTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func signature(_ app: XCUIApplication) -> String {
        (app.buttons.allElementsBoundByIndex.map { "\($0.label)|\($0.isSelected)" } + app.staticTexts.allElementsBoundByIndex.map(\.label)).joined(separator: ";")
    }

    /// 그림판 도구 막대 · 아래 막대
    func test01_CanvasButtons() {
        let app = QA.launch()
        QA.setAnimationMode(app, on: true)
        app.buttons["따라 그리기 1"].tap(); sleep(3)
        QA.dismissTip(app)
        let tools = ["옮기기", "지우개", "가는 붓", "굵은 붓", "보통 붓", "붓", "빨강", "파랑", "흰색", "검정",
                     "동그라미 도장", "네모 도장", "세모 도장", "하트 도장", "별 도장", "꽃 도장", "고양이 도장", "자동차 도장"]
        var dead: [String] = []
        for t in tools {
            let b = app.buttons[t].firstMatch
            guard b.exists else { dead.append("\(t)(없음)"); continue }
            b.tap(); usleep(400_000)
            if !app.buttons[t].firstMatch.isSelected { dead.append(t) }
            XCTAssertEqual(app.state, .runningForeground, "\(t) 를 누르니 앱이 죽었다")
        }
        print("CANVAS not-selected-after-tap:", dead)
        // 같이 그리기 → 닫을 수 있어야 한다
        app.buttons["person.2"].tap(); sleep(2)
        QA.snap(self, app, "canvasTogether")
        let before = app.buttons["house.fill"].isHittable
        app.swipeDown(velocity: .fast); sleep(1)
        if !app.buttons["house.fill"].isHittable { app.otherElements["PopoverDismissRegion"].firstMatch.tap(); sleep(1) }
        XCTAssertTrue(app.buttons["house.fill"].isHittable, "같이 그리기 창을 닫을 수 없다 (before=\(before))")
        // 재생 막대 숨기기 → 다시 보이게 할 수 있어야 한다
        app.buttons["chevron.down"].tap(); sleep(1)
        QA.snap(self, app, "barHidden")
        let reshow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chevron.up' OR label CONTAINS '보이기'")).firstMatch
        XCTAssertTrue(reshow.exists, "재생 막대를 숨기면 다시 꺼낼 버튼이 없다")
        if reshow.exists { reshow.tap(); sleep(1); XCTAssertTrue(app.buttons["다음 그림 그리기"].exists, "재생 막대가 다시 나오지 않는다") }
        // 이전 그림
        app.buttons["다음 그림 그리기"].tap(); sleep(1)
        XCTAssertTrue(app.buttons["이전 그림"].isEnabled, "2장에서 이전 그림이 눌리지 않는다")
        app.buttons["이전 그림"].tap(); sleep(1)
        XCTAssertTrue((app.sliders.firstMatch.value as? String ?? "").hasPrefix("1 "), "이전 그림을 눌러도 1장으로 안 돌아간다")
        QA.goHome(app)
        XCTAssertTrue(app.buttons["gearshape"].exists, "그림판에서 홈으로 돌아갈 수 없다")
    }

    /// 설정 안의 줄들: 열리고, 돌아올 수 있어야 한다.
    func test02_SettingsRows() {
        let app = QA.launch()
        QA.openSettings(app)
        let rows = ["도장 고르기", "그림 넣기", "작품 정리", "휴지통", "피드백 보내기", "Siri와 단축어", "백업 및 복원", "앞으로 만들 기능", "개발자 응원하기", "Pro 선물하기", "평생 이용권"]
        var problems: [String] = []
        for r in rows {
            var b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", r)).firstMatch
            if !b.exists || !b.isHittable { app.swipeUp(); sleep(1); b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", r)).firstMatch }
            if !b.exists || !b.isHittable { app.swipeDown(); app.swipeDown(); sleep(1); b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", r)).firstMatch }
            guard b.exists else { problems.append("\(r): 못 찾음"); continue }
            let sig0 = signature(app)
            b.tap(); sleep(2)
            QA.snap(self, app, "row_\(r)", dump: false)
            if app.state != .runningForeground { problems.append("\(r): 앱이 죽음"); app.launch(); QA.openSettings(app); continue }
            if signature(app) == sig0 { problems.append("\(r): 눌러도 반응 없음") }
            // 돌아오기: 뒤로 · 닫기 · 아래로 쓸기
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists && back.isHittable { back.tap() }
            else if app.buttons["xmark.circle.fill"].exists { app.buttons["xmark.circle.fill"].firstMatch.tap() }
            else { app.swipeDown(velocity: .fast) }
            sleep(2)
            if !app.staticTexts["설정"].exists && !app.buttons["gearshape"].exists { problems.append("\(r): 돌아오기 어려움"); QA.snap(self, app, "stuck_\(r)") }
            if !app.staticTexts["설정"].exists { QA.goHome(app); if app.buttons["gearshape"].exists { QA.openSettings(app) } }
        }
        for p in problems { print("SETTINGROW " + p) }
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: " / "))
    }

    /// 홈의 동영상 링크: 주소 없이는 '열기' 가 잠겨 있고, 엉뚱한 주소를 넣으면 알려 준다.
    func test03_VideoLinkBadURL() {
        let app = QA.launch()
        QA.setAnimationMode(app, on: true)
        app.buttons["동영상 링크 열기"].tap(); sleep(2)
        let open = app.buttons["열기"]
        XCTAssertFalse(open.isEnabled, "주소가 비었는데 열기가 눌린다")
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText("hello")
        sleep(1)
        if open.isEnabled { open.tap(); sleep(4) }
        QA.snap(self, app, "badLink")
        XCTAssertEqual(app.state, .runningForeground, "엉뚱한 주소에서 앱이 죽었다")
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        print("BADLINK", open.isEnabled, texts)
    }
}
