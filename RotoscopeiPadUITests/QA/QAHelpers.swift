import XCTest

/// QA 시험이 같이 쓰는 도움 함수.
enum QA {
    /// 늘 새로 깐 것처럼 켠다: `-UITestFresh` 가 작품과 설정을 비우고, 첫 실행 안내는 건너뛴다.
    /// 앞 시험의 작품이 남아 무료 3개 한도에 걸리는 일이 없게 한다. 다시 켤 때는 `relaunch` 를 쓴다.
    static func launch(_ lang: String = "ko", _ locale: String = "ko_KR", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestFresh", "-hasSeenOnboarding", "YES",
                                "-AppleLanguages", "(\(lang))", "-AppleLocale", locale] + extra
        app.launch()
        waitHome(app)
        return app
    }
    static func waitHome(_ app: XCUIApplication) {
        _ = app.buttons.matching(NSPredicate(format: "identifier IN {'gearshape', 'house.fill'}")).firstMatch.waitForExistence(timeout: 20)
        goHome(app)
    }
    static func goHome(_ app: XCUIApplication) {
        for _ in 0..<3 where !app.buttons["gearshape"].exists {
            if app.buttons["house.fill"].exists { app.buttons["house.fill"].tap(); sleep(2) }
            else if app.buttons["xmark.circle.fill"].exists { app.buttons["xmark.circle.fill"].tap(); sleep(1) }
            else { break }
        }
    }
    /// 보호자 확인 문제("7 × 8 =")를 화면에서 읽어 푼다.
    @discardableResult
    static func solveParentGate(_ app: XCUIApplication) -> Bool {
        let q = app.staticTexts.allElementsBoundByIndex.map(\.label).first { $0.contains("×") || $0.contains("+") }
        guard let q else { return false }
        let nums = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard nums.count >= 2 else { return false }
        let ans = q.contains("×") ? nums[0] * nums[1] : nums[0] + nums[1]
        for ch in String(ans) { app.buttons[String(ch)].firstMatch.tap() }
        let ok = app.buttons["checkmark"]
        if ok.exists { ok.tap() }
        sleep(2)
        return true
    }
    static let artworks = NSPredicate(format: "label == %@ OR label == %@", "내 작품", "My Artwork")
    /// 작품은 홈 맨 아래에 놓인다. 화면 밖의 칸은 목록에 없을 수 있어 끝까지 내려 세고 맨 위로 돌아온다.
    static func artworkCount(_ app: XCUIApplication) -> Int {
        scrollHome(app, toTop: false)
        let n = app.buttons.matching(artworks).count
        scrollHome(app, toTop: true)
        return n
    }
    /// 홈을 끝까지 쓸어 올리거나 내린다. 칸의 자리가 더 안 바뀌면 끝이다.
    static func scrollHome(_ app: XCUIApplication, toTop: Bool) {
        func place() -> String { app.buttons.allElementsBoundByIndex.map { "\($0.label)\(Int($0.frame.minY))" }.joined() }
        var last = place()
        for _ in 0..<10 {
            if toTop { app.swipeDown(velocity: .fast) } else { app.swipeUp(velocity: .fast) }
            let now = place()
            if now == last { return }
            last = now
        }
    }
    /// 홈의 칸을 화면 안으로 데려온다(맨 위부터 조금씩 내려가며 찾는다).
    static func reveal(_ app: XCUIApplication, _ query: @autoclosure () -> XCUIElement) -> XCUIElement {
        let h = app.windows.firstMatch.frame.height
        func inside() -> Bool { let e = query(); return e.exists && e.frame.midY > h * 0.1 && e.frame.midY < h * 0.92 }
        if inside() { return query() }
        scrollHome(app, toTop: true)
        for _ in 0..<12 where !inside() { app.swipeUp(velocity: .slow) }
        return query()
    }
    /// 홈의 칸을 찾아 누른다. 없으면 시험이 여기서 실패한다.
    static func tapHome(_ app: XCUIApplication, _ label: String) { reveal(app, app.buttons[label].firstMatch).tap() }
    /// 홈의 칸을 눌러 그림판을 연다.
    static func openCanvas(_ app: XCUIApplication, _ label: String) {
        tapHome(app, label)
        XCTAssertTrue(app.buttons["house.fill"].waitForExistence(timeout: 10), "\(label) 을 눌렀는데 그림판이 안 열린다")
        sleep(1)
        dismissTip(app)
    }
    static func openBlank(_ app: XCUIApplication) { openCanvas(app, "빈 종이 스케치북 만들기") }
    /// 시스템 권한 창에서 '허용 안 함' 을 고른다. 창이 떴으면 true.
    static func denyPermission(_ springboard: XCUIApplication) -> Bool {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 8) else { return false }
        for name in ["허용 안 함", "Don’t Allow", "Don't Allow"] where alert.buttons[name].exists {
            alert.buttons[name].firstMatch.tap()
            return true
        }
        XCTFail("허용 안 함 단추를 못 찾았다: \(alert.debugDescription)")
        return false
    }
    static func snap(_ tc: XCTestCase, _ app: XCUIApplication, _ name: String, dump: Bool = true) {
        if dump { print("=== DUMP \(name) ===\n" + app.debugDescription) }
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; tc.add(a)
    }
}

extension QA {
    static func openSettings(_ app: XCUIApplication) {
        app.buttons["gearshape"].tap(); sleep(2)
        solveParentGate(app)
    }
    /// 설정의 '움직이는 그림 만들기'(첫 번째 스위치)를 원하는 값으로 두고 홈으로 돌아온다.
    static func setAnimationMode(_ app: XCUIApplication, on: Bool) {
        openSettings(app)
        let sw = app.switches.firstMatch
        if sw.waitForExistence(timeout: 5) {
            let isOn = (sw.value as? String) == "1"
            if isOn != on { sw.switches.firstMatch.exists ? sw.switches.firstMatch.tap() : sw.tap(); sleep(1) }
        }
        closeSettings(app)
    }
    /// 설정은 아이폰 · 아이패드 모두 시트다. 아이패드는 바깥을 누르고, 아이폰은 제목을 아래로 끌어 닫는다.
    static func closeSettings(_ app: XCUIApplication) {
        for _ in 0..<4 where !isHome(app) {
            let w = app.windows.firstMatch
            if app.buttons["xmark.circle.fill"].exists { app.buttons["xmark.circle.fill"].firstMatch.tap() }
            else if UIDevice.current.userInterfaceIdiom == .pad { w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap() }
            else {
                w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.11))
                    .press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            }
            sleep(1)
        }
    }
    /// 홈이 맨 앞에 있는가(시트가 덮고 있으면 아니다).
    static func isHome(_ app: XCUIApplication) -> Bool {
        app.buttons["gearshape"].exists && app.buttons["gearshape"].isHittable && !app.switches.firstMatch.exists
    }
}

extension QA {
    /// 그림판 영역(화면 가운데)에서 진한 색 점의 비율(0~1)을 센다. 연한 밑그림 · 흰 종이는 세지 않는다.
    static func inkRatio(_ app: XCUIApplication) -> Double {
        let shot = app.screenshot().image
        guard let cg = shot.cgImage else { return -1 }
        // 화면 높이의 35%~85% 를 그림판으로 본다.
        let y0 = Int(Double(cg.height) * 0.35), y1 = Int(Double(cg.height) * 0.85)
        guard let crop = cg.cropping(to: CGRect(x: 0, y: y0, width: cg.width, height: y1 - y0)) else { return -1 }
        let w = crop.width / 4, h = crop.height / 4
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
        var dark = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let r = Int(px[i]), g = Int(px[i+1]), b = Int(px[i+2])
            let lum = (r * 299 + g * 587 + b * 114) / 1000
            let sat = max(r, g, b) - min(r, g, b)
            if lum < 90 || sat > 120 { dark += 1 }
        }
        return Double(dark) / Double(w * h)
    }
    /// 그림판 가운데쯤에 굵게 줄을 긋는다(언어와 상관없이 화면 자리로).
    static func scribble(_ app: XCUIApplication, _ k: Double = 0) {
        let w = app.windows.firstMatch
        let a = w.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45 + k))
        let b = w.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.65 + k))
        a.press(forDuration: 0.15, thenDragTo: b)
        let c = w.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45 + k))
        let d = w.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.65 + k))
        c.press(forDuration: 0.15, thenDragTo: d)
        sleep(1)
    }
    /// 그림판 위에 뜨는 Siri 안내 카드를 닫는다.
    static func dismissTip(_ app: XCUIApplication) {
        let x = app.buttons.matching(identifier: "xmark").firstMatch
        if x.exists && x.isHittable { x.tap(); sleep(1) }
    }
    /// 강제로 끄고 다시 켠다. 저장을 보는 자리이므로 비우는 인자는 뺀다.
    static func relaunch(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-UITestFresh" }
        app.launch()
        waitHome(app)
    }
}

extension QA {
    /// 시뮬레이터 사진 보관함에 든 파일(확장자로 거른다). 시험 러너가 시뮬레이터 안에서 돌 때만 보인다.
    static func savedMedia(_ exts: [String]) -> [String] {
        let root = (ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] ?? "") + "/Media/DCIM"
        return (FileManager.default.enumerator(atPath: root)?.allObjects as? [String] ?? []).filter { exts.contains(($0 as NSString).pathExtension.lowercased()) }
    }
    static let photoExts = ["jpg", "jpeg", "png", "heic"]
    static let movieExts = ["mp4", "mov"]
    /// 시스템 사진 권한 창에서 허용을 고른다. 창이 떴으면 true.
    static func allowPhotos() -> Bool {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.waitForExistence(timeout: 30) else { return false }
        for name in ["허용", "전체 접근 허용", "Allow", "Allow Full Access"] where alert.buttons[name].exists { alert.buttons[name].firstMatch.tap(); return true }
        XCTFail("허용 단추를 못 찾았다: \(alert.buttons.allElementsBoundByIndex.map(\.label))")
        return false
    }
}
