import XCTest

/// 언어마다 주요 화면을 돌며 번역 안 된 글 · 키가 그대로 보이는 글 · 죽는 화면을 잡는다.
/// 문구가 아니라 자리 · 식별자로 찾는다.
final class QALocaleTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private var seen: [String: [String]] = [:]

    private func collect(_ app: XCUIApplication, _ screen: String) {
        var labels: [String] = []
        for q in [app.staticTexts, app.buttons, app.switches, app.sliders, app.textFields, app.links] {
            for e in q.allElementsBoundByIndex where e.exists {
                let l = e.label.trimmingCharacters(in: .whitespacesAndNewlines)
                if !l.isEmpty { labels.append(l) }
                if let v = e.value as? String, !v.isEmpty, v.count > 1, Double(v) == nil { labels.append("[v]" + v) }
            }
        }
        seen[screen] = labels
        QA.snap(self, app, screen, dump: false)
        XCTAssertEqual(app.state, .runningForeground, "\(screen) 에서 앱이 죽었다")
    }

    private func check(lang: String) {
        var bad: [String] = []
        let key = try! NSRegularExpression(pattern: "^[a-z][a-zA-Z0-9]*([._][a-zA-Z0-9]+)+$")
        for (screen, labels) in seen.sorted(by: { $0.key < $1.key }) {
            for l in Set(labels) {
                let r = NSRange(l.startIndex..., in: l)
                if key.firstMatch(in: l, range: r) != nil { bad.append("\(screen): 키가 그대로 보임 '\(l)'") }
                if lang != "ko", l.range(of: "\\p{Hangul}", options: .regularExpression) != nil { bad.append("\(screen): 한글이 보임 '\(l)'") }
                if lang == "ko", l.range(of: "^[A-Za-z][A-Za-z ,.'!?]{6,}$", options: .regularExpression) != nil { bad.append("\(screen): 영어가 보임 '\(l)'") }
            }
            print("LABELS[\(lang)] \(screen): " + Array(Set(labels)).sorted().joined(separator: " | "))
        }
        for b in bad { print("LOCALEBAD[\(lang)] " + b) }
        XCTAssertTrue(bad.isEmpty, "번역 문제 \(bad.count)건: " + bad.prefix(8).joined(separator: " / "))
    }

    /// 홈의 칸들(문구와 상관없이 놓인 차례로). 잠긴 색칠 놀이 6칸(lock.fill) 바로 다음이 따라 그리기 1 이다.
    private func tile(_ app: XCUIApplication, tracing n: Int) -> XCUIElement {
        let tiles = app.scrollViews.firstMatch.buttons
        let ids = tiles.allElementsBoundByIndex.map(\.identifier)
        guard let lastColoring = ids.lastIndex(of: "lock.fill") else { return tiles.element(boundBy: 9_999) }
        return tiles.element(boundBy: lastColoring + n)
    }

    private func walk(_ lang: String, _ locale: String) {
        let app = QA.launch(lang, locale)
        let tiles = app.scrollViews.firstMatch.buttons
        collect(app, "\(lang)_1home")
        // 빈 종이(첫 칸)
        tiles.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["house.fill"].waitForExistence(timeout: 10), "첫 칸을 눌렀는데 그림판이 안 열린다")
        sleep(1); QA.scribble(app)
        collect(app, "\(lang)_2blank")
        app.buttons["trash.fill"].tap(); sleep(1)
        collect(app, "\(lang)_3clearConfirm")
        app.buttons["xmark"].firstMatch.tap(); sleep(1)
        QA.goHome(app)
        // 작품 길게 누르기. 작품 칸은 다른 칸보다 커서 목록 순서로는 맨 끝이 아니다 → 아래쪽 끝이 가장 낮은 칸이 작품이다.
        QA.scrollHome(app, toTop: false)
        collect(app, "\(lang)_4homeEnd")
        let lowest = tiles.allElementsBoundByIndex.map(\.frame.maxY).enumerated().max { $0.element < $1.element }!.offset
        tiles.element(boundBy: lowest).press(forDuration: 1.5); sleep(1)
        XCTAssertTrue(app.buttons["trash"].exists, "작품을 길게 눌렀는데 메뉴가 안 뜬다")
        collect(app, "\(lang)_4artMenu")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap(); sleep(1)
        QA.goHome(app)
        QA.scrollHome(app, toTop: true)
        // 설정
        app.buttons["gearshape"].tap(); sleep(2)
        collect(app, "\(lang)_5parentGate")
        QA.solveParentGate(app)
        XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 5), "설정이 안 열린다")
        collect(app, "\(lang)_6settings")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_7settings2")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_8settings3")
        app.swipeDown(); app.swipeDown(); sleep(1)
        QA.closeSettings(app)
        // 따라 그리기 1
        QA.reveal(app, tile(app, tracing: 1)).tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 10), "따라 그리기 그림판이 안 열린다")
        sleep(1)
        collect(app, "\(lang)_10trace")
        QA.dismissTip(app)
        QA.goHome(app)
        // 잠긴 세트 → 어른 확인 → 결제 화면
        QA.reveal(app, tile(app, tracing: 3)).tap(); sleep(2)
        XCTAssertTrue(QA.solveParentGate(app), "잠긴 세트를 눌렀는데 어른 확인이 안 뜬다"); sleep(2)
        collect(app, "\(lang)_11paywall")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_12paywall2")
        // 이용권이 있는 집의 색칠 놀이(번호 1 로 끝나는 첫 칸)
        app.terminate()
        let owner = QA.launch(lang, locale, extra: ["-freeTier.legacyChecked", "YES", "-freeTier.legacyUser", "YES",
                                                    "-leeo.paywall.grandfathered.gyvotvkb7spi", "YES"])
        let coloring = owner.scrollViews.firstMatch.buttons.matching(NSPredicate(format: "label ENDSWITH ' 1'")).firstMatch
        QA.reveal(owner, coloring).tap()
        XCTAssertTrue(owner.otherElements["coloringPage"].waitForExistence(timeout: 5), "색칠 놀이가 안 열린다")
        collect(owner, "\(lang)_13coloring")
        check(lang: lang)
    }

    func test_ko() { walk("ko", "ko_KR") }
    func test_enUS() { walk("en-US", "en_US") }
}
