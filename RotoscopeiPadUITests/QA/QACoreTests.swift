import XCTest

/// 스토어가 약속한 핵심 기능과 저장을 실제 화면에서 끝까지 따라간다. (한국어 고정)
/// 각 시험은 `QA.launch` 가 작품 · 설정을 비운 채 시작하므로 한꺼번에 돌려도 서로 섞이지 않는다.
final class QACoreTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func fail(_ app: XCUIApplication, _ name: String) { QA.snap(self, app, "FAIL_" + name) }

    /// 빈 종이에 그린 그림이 홈에 작품으로 남고, 앱을 강제로 끄고 켜도 그림이 그대로다.
    func test01_BlankSketchbookSurvivesRelaunch() {
        let app = QA.launch()
        let before = QA.artworkCount(app)
        QA.openBlank(app)
        app.buttons["굵은 붓"].tap()
        let ink0 = QA.inkRatio(app)
        QA.scribble(app)
        let ink1 = QA.inkRatio(app)
        XCTAssertGreaterThan(ink1, ink0 + 0.003, "줄을 그었는데 그림판에 선이 안 보인다")
        QA.goHome(app)
        XCTAssertEqual(QA.artworkCount(app), before + 1, "그린 작품이 홈에 없다")
        QA.relaunch(app)
        XCTAssertEqual(QA.artworkCount(app), before + 1, "다시 켠 홈에 작품이 없다")
        QA.tapHome(app, "내 작품"); sleep(2)
        let ink2 = QA.inkRatio(app)
        print("INK blank", ink0, ink1, ink2)
        XCTAssertGreaterThan(ink2, ink0 + (ink1 - ink0) * 0.5, "다시 연 작품에 그린 선이 없다")
        if ink2 <= ink0 + (ink1 - ink0) * 0.5 { fail(app, "blankRelaunch") }
    }

    /// 따라 그리기: 두 장을 그리고 재생하면 움직이고, 다시 켜도 두 장이 남아 있다.
    func test02_TracingFlipbookPlaysAndSurvives() {
        let app = QA.launch()
        QA.openCanvas(app, "따라 그리기 1")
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
        // 20장 가운데 그린 것은 2장뿐이라 띄엄띄엄 찍으면 놓친다. 바뀌는 것을 볼 때까지 최대 60번 찍는다.
        while samples.count < 60, (samples.max() ?? 0) - (samples.min() ?? 0) <= 0.001 { samples.append(QA.inkRatio(app)) }
        print("PLAY samples", samples)
        QA.snap(self, app, "playing")
        XCTAssertGreaterThan((samples.max() ?? 0) - (samples.min() ?? 0), 0.001, "재생을 눌렀는데 그림이 움직이지 않는다")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(2)
        QA.goHome(app)
        QA.relaunch(app)
        let art = QA.reveal(app, app.buttons["내 작품"].firstMatch)
        XCTAssertTrue(art.exists, "다시 켠 홈에 따라 그린 작품이 없다")
        art.tap(); sleep(3)
        let s = app.sliders.firstMatch
        print("REOPEN slider", s.value as Any)
        QA.dismissTip(app)
        // 슬라이더를 끌면 좁은 화면에서는 1장에 딱 안 멈춘다 → '이전 그림' 으로 1장까지 간다.
        for _ in 0..<20 where !(s.value as? String ?? "").hasPrefix("1 ") { app.buttons["이전 그림"].tap(); usleep(400_000) }
        print("REOPEN slider after", s.value as Any)
        XCTAssertTrue((s.value as? String ?? "").hasPrefix("1 "), "이전 그림으로 1장까지 갈 수 없다")
        let r1 = QA.inkRatio(app)
        print("REOPEN ink", r1)
        QA.snap(self, app, "reopenTrace")
        XCTAssertGreaterThan(r1, 0.003, "다시 연 작품의 1장에 그림이 없다")
        app.buttons["다음 그림 그리기"].tap(); sleep(1)
        XCTAssertTrue((s.value as? String ?? "").hasPrefix("2 "))
        XCTAssertGreaterThan(QA.inkRatio(app), 0.003, "다시 연 작품의 2장에 그림이 없다")
    }

    /// 무료는 작품 3개까지. 4번째를 만들려 하면 막혀야 하고, 작품 수는 3 이다.
    func test03_FreeArtworkLimitIsThree() {
        let app = QA.launch()
        for i in 0..<3 {
            QA.openBlank(app)
            QA.scribble(app); QA.goHome(app)
            XCTAssertEqual(QA.artworkCount(app), i + 1)
        }
        QA.tapHome(app, "빈 종이 스케치북 만들기"); sleep(2)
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
        let b = QA.reveal(app, app.buttons["따라 그리기 3"])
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
        QA.openBlank(app)
        QA.scribble(app); QA.goHome(app)
        XCTAssertEqual(QA.artworkCount(app), 1)
        QA.reveal(app, app.buttons["내 작품"].firstMatch).press(forDuration: 1.5); sleep(1)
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
        QA.openBlank(app)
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
        QA.openBlank(app)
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

    /// 설정의 '움직이는 그림 만들기' 는 처음에 켜져 있고, 끄고 켠 것이 앱을 다시 켜도 남는다.
    /// 끄면 설정의 설명대로 빈 종이 스케치북과 색칠 놀이만 보인다.
    func test08_SettingSurvivesRelaunch() {
        let app = QA.launch()
        XCTAssertTrue(QA.reveal(app, app.buttons["따라 그리기 1"]).exists, "처음 켠 홈에 따라 그리기가 없다")
        QA.setAnimationMode(app, on: false)
        QA.relaunch(app)
        XCTAssertFalse(QA.reveal(app, app.buttons["따라 그리기 1"]).exists, "끈 설정이 다시 켜니 켜졌다")
        XCTAssertTrue(QA.reveal(app, app.buttons["빈 종이 스케치북 만들기"]).exists)
        XCTAssertTrue(QA.reveal(app, app.buttons["색칠 놀이 1"]).exists, "끄면 색칠 놀이는 남는다고 했는데 없다")
        QA.setAnimationMode(app, on: true)
        QA.relaunch(app)
        XCTAssertTrue(QA.reveal(app, app.buttons["따라 그리기 1"]).exists, "켠 설정이 다시 켜니 꺼졌다")
    }

    /// 처음 깐 사용자가 홈에서 스토어가 약속한 따라 그리기 10가지 · 동영상 불러오기 · 링크를 볼 수 있다.
    func test09_FreshInstallShowsPromisedFeatures() {
        let app = QA.launch()
        QA.snap(self, app, "freshHome")
        for name in ["사진에서 동영상 가져오기", "동영상 링크 열기"] + (1...10).map({ "따라 그리기 \($0)" }) {
            XCTAssertTrue(QA.reveal(app, app.buttons[name]).exists, "처음 깐 홈에 \(name) 이(가) 없다")
        }
    }

    /// 스토어가 말한 그리기 도구가 모두 있다: 도장 8가지 · 색 10가지 · 굵기 3가지 · 지우개 · 한 번에 지우기.
    /// (예전 '되돌리기' 시험 자리. 스토어 문구 25개 언어에서 그 약속이 빠져 지금 약속으로 바꿨다.)
    func test10_PromisedDrawingToolsExist() {
        let app = QA.launch()
        QA.openBlank(app)
        let colors = ["빨강", "주황", "노랑", "초록", "파랑", "남색", "보라", "분홍", "흰색", "검정"]
        let stamps = ["하트", "동그라미", "네모", "세모", "별", "꽃", "자동차", "새"].map { $0 + " 도장" }
        for name in ["지우개", "이 장 모두 지우기", "가는 붓", "보통 붓", "굵은 붓"] + colors + stamps {
            XCTAssertTrue(app.buttons[name].firstMatch.exists, "스토어가 말한 \(name) 이(가) 그림판에 없다")
        }
        // 기본 도장은 9개(스토어의 8가지 + 고양이)이고, 모두 화면 안에서 눌린다.
        let window = app.windows.firstMatch.frame
        let shown = app.buttons.allElementsBoundByIndex.filter { $0.label.hasSuffix(" 도장") }
        print("STAMPS", shown.map { "\($0.label) \($0.frame)" })
        XCTAssertEqual(Set(shown.map(\.label)), Set(stamps + ["고양이 도장"]), "처음 그림판의 도장이 9개(스토어 8가지 + 고양이)가 아니다")
        for b in shown {
            XCTAssertTrue(window.contains(b.frame) && b.isHittable, "\(b.label) 이 화면 밖에 있거나 눌리지 않는다: \(b.frame)")
        }
        for (a, b) in zip(shown, shown.dropFirst()) where abs(a.frame.midY - b.frame.midY) < 4 {
            XCTAssertLessThanOrEqual(a.frame.maxX, b.frame.minX + 1, "\(a.label) 과 \(b.label) 이 겹친다")
        }
        QA.snap(self, app, "tools", dump: false)
    }

    /// 스토어: "빈 종이 스케치북 — 밑그림 없이 하얀 종이 한 장에 마음대로 그려요. 완성한 그림은 사진으로 저장돼요."
    /// (예전 '빈 종이 플립북' 시험 자리. 25개 언어 스토어 문구가 한 장짜리 스케치북으로 바뀌어 지금 약속을 본다.)
    /// 빈 종이에 그린 그림을 저장하면 사진 앱에 사진이 한 장 늘어야 한다. 동영상으로 저장되면 약속과 다르다.
    func test11_BlankSketchbookSavesAsPhoto() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("사용자의 실제 사진 앱을 건드리지 않는다")
        #endif
        XCUIApplication().resetAuthorizationStatus(for: .photos)
        // 허용한 채로 끝내면 권한 거절을 보는 다른 시험이 창을 못 본다.
        addTeardownBlock { @MainActor in XCUIApplication().resetAuthorizationStatus(for: .photos) }
        let app = QA.launch()
        QA.openBlank(app)
        app.buttons["굵은 붓"].tap()
        let ink0 = QA.inkRatio(app)
        QA.scribble(app)
        XCTAssertGreaterThan(QA.inkRatio(app), ink0 + 0.003, "빈 종이에 줄을 그었는데 선이 안 보인다")
        let save = app.buttons["사진 앱에 저장"].firstMatch
        XCTAssertTrue(save.exists && save.isHittable, "빈 종이 그림판에 사진으로 저장하는 버튼이 없다")
        guard save.exists else { fail(app, "blankNoSave"); return }
        let photos = QA.savedMedia(QA.photoExts), movies = QA.savedMedia(QA.movieExts)
        save.tap()
        XCTAssertTrue(QA.allowPhotos(), "사진 권한 창이 안 떴다")
        let end = Date().addingTimeInterval(40)
        while Date() < end, QA.savedMedia(QA.photoExts + QA.movieExts).count <= photos.count + movies.count { usleep(300_000) }
        sleep(2)
        let newPhotos = QA.savedMedia(QA.photoExts).filter { !photos.contains($0) }
        let newMovies = QA.savedMedia(QA.movieExts).filter { !movies.contains($0) }
        print("BLANK SAVE photos", newPhotos, "movies", newMovies)
        QA.snap(self, app, "blankSaved", dump: false)
        XCTAssertEqual(newPhotos.count, 1, "빈 종이 그림을 저장했는데 사진 앱에 사진이 한 장 늘지 않았다 (새 동영상 \(newMovies.count)개)")
        XCTAssertEqual(newMovies.count, 0, "사진으로 저장된다고 했는데 동영상이 저장됐다")
        if newPhotos.count != 1 { fail(app, "blankSaveNoPhoto") }
        XCTAssertEqual(app.state, .runningForeground)
        // 저장한 뒤에도 그림은 그대로 그림판에 있다.
        XCTAssertGreaterThan(QA.inkRatio(app), ink0 + 0.003, "저장하고 나니 그림이 사라졌다")
    }

    /// 색칠 놀이(이용권): 칠한 색이 앱을 강제로 끄고 다시 켜도 남아 있다.
    func test12_ColoringSurvivesRelaunch() {
        let app = QA.launch(extra: ["-freeTier.legacyChecked", "YES", "-freeTier.legacyUser", "YES",
                                    "-leeo.paywall.grandfathered.gyvotvkb7spi", "YES"])
        let page = app.otherElements["coloringPage"]
        QA.tapHome(app, "색칠 놀이 1")
        XCTAssertTrue(page.waitForExistence(timeout: 5), "색칠 놀이가 안 열린다")
        sleep(1)
        let blank = QA.inkRatio(app)
        app.buttons["빨강"].tap()
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1)
        let painted = QA.inkRatio(app)
        XCTAssertGreaterThan(painted, blank + 0.003, "칸을 눌렀는데 색이 안 칠해진다")
        app.buttons["홈으로"].tap()
        XCTAssertTrue(app.buttons["gearshape"].waitForExistence(timeout: 5))
        QA.relaunch(app)
        QA.tapHome(app, "색칠 놀이 1")
        XCTAssertTrue(page.waitForExistence(timeout: 5)); sleep(1)
        let again = QA.inkRatio(app)
        print("INK coloring", blank, painted, again)
        XCTAssertEqual(again, painted, accuracy: (painted - blank) * 0.3, "칠한 색이 다시 켜니 사라졌다")
        QA.snap(self, app, "coloringReopened")
    }

    /// 설정의 '도장 고르기': 처음 그림판에 없는 도장(토끼)을 더하면 그림판에 나오고, 찍히고, 다시 켜도 남는다.
    /// (예전에는 새 도장으로 봤다. 새가 기본 도장이 되어 기본에 없는 도장으로 바꿨다.)
    func test13_StampPickerChoiceSurvivesRelaunch() {
        let app = QA.launch()
        QA.openBlank(app)
        XCTAssertFalse(app.buttons["토끼 도장"].exists, "토끼 도장 은 처음엔 없다고 보고 쓴 시험이다 — 기본 도장이 바뀌었으면 시험을 고친다")
        QA.goHome(app)
        QA.openSettings(app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '도장 고르기'")).firstMatch.tap(); sleep(2)
        QA.snap(self, app, "stampPicker")
        let pick = app.buttons.matching(NSPredicate(format: "label == '토끼 도장'")).firstMatch
        XCTAssertTrue(pick.exists, "도장 고르기에 토끼 도장이 없다")
        guard pick.exists else { return }
        pick.tap(); sleep(1)
        QA.relaunch(app)
        QA.openBlank(app)
        let stamp = app.buttons["토끼 도장"].firstMatch
        XCTAssertTrue(stamp.exists, "고른 토끼 도장이 다시 켠 그림판에 없다")
        QA.snap(self, app, "stampsAfterPick", dump: false)
        guard stamp.exists else { return }
        XCTAssertTrue(stamp.isHittable, "고른 토끼 도장이 화면에서 눌리지 않는 자리에 있다: \(stamp.frame)")
        let before = QA.inkRatio(app)
        stamp.tap()
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap(); sleep(1)
        XCTAssertGreaterThan(QA.inkRatio(app), before + 0.002, "토끼 도장을 찍었는데 그림판에 안 나타난다")
    }

    /// 휴지통에서 되살린 작품이 홈에 다시 나오고, 앱을 다시 켜도 있다. (설정: "되살리면 홈에 다시 나와요")
    func test14_RestoreFromTrashSurvivesRelaunch() {
        let app = QA.launch()
        QA.openBlank(app)
        QA.scribble(app); QA.goHome(app)
        QA.reveal(app, app.buttons["내 작품"].firstMatch).press(forDuration: 1.5); sleep(1)
        app.buttons["trash"].tap(); sleep(2)
        XCTAssertEqual(QA.artworkCount(app), 0)
        QA.openSettings(app)
        let trash = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '휴지통'")).firstMatch
        if !trash.isHittable { app.swipeUp(); sleep(1) }
        trash.tap(); sleep(2)
        app.buttons.matching(NSPredicate(format: "label == '내 작품' AND value != ''")).firstMatch.tap(); sleep(1)
        QA.snap(self, app, "trashItemTapped")
        let restore = app.buttons.matching(NSPredicate(format: "label CONTAINS '되살리'")).firstMatch
        XCTAssertTrue(restore.exists, "되살리는 버튼이 없다")
        guard restore.exists else { return }
        restore.tap(); sleep(1)
        QA.relaunch(app)
        XCTAssertEqual(QA.artworkCount(app), 1, "되살린 작품이 홈에 없다")
    }

    /// 설정의 'Siri와 단축어' 화면이 빈 종이를 스케치북이라고 부른다(스토어 문구와 같은 말). 빈 종이 플립북이라는 말이 남아 있으면 안 된다.
    func test15_ShortcutsScreenCallsBlankPaperASketchbook() {
        let app = QA.launch()
        QA.openSettings(app)
        var row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Siri'")).firstMatch
        if !row.exists || !row.isHittable { app.swipeUp(); sleep(1); row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Siri'")).firstMatch }
        row.tap(); sleep(2)
        let texts = app.staticTexts.allElementsBoundByIndex.map(\.label)
        print("SHORTCUTS", texts)
        XCTAssertTrue(texts.contains("빈 종이 스케치북"), "단축어 화면에 빈 종이 스케치북이 없다")
        XCTAssertTrue(texts.contains("따라 그리기"), "단축어 화면에 따라 그리기가 없다")
        XCTAssertFalse(texts.contains { $0.contains("플립북") }, "단축어 화면에 플립북이라는 말이 남아 있다")
    }
}
