import XCTest

/// QA 시험이 같이 쓰는 도움 함수.
enum QA {
    static func launch(_ lang: String = "ko", _ locale: String = "ko_KR", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale] + extra
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 20)
        sleep(2)
        goHome(app)
        return app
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
    static func artworkCount(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "내 작품", "My Artwork")).count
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
    static func closeSettings(_ app: XCUIApplication) {
        let done = app.navigationBars.buttons.firstMatch
        if app.buttons["xmark.circle.fill"].exists { app.buttons["xmark.circle.fill"].tap() }
        else if done.exists { done.tap() }
        else { app.swipeDown(velocity: .fast) }
        sleep(2)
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
    static func relaunch(_ app: XCUIApplication) {
        app.terminate()
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 20)
        sleep(2)
        goHome(app)
    }
}
