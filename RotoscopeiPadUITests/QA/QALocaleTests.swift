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

    private func walk(_ lang: String, _ locale: String) {
        let app = QA.launch(lang, locale)
        let w = app.windows.firstMatch
        collect(app, "\(lang)_1home")
        // 빈 종이
        app.buttons.element(boundBy: 1).tap(); sleep(2)
        collect(app, "\(lang)_2blank")
        app.buttons["trash.fill"].tap(); sleep(1)
        collect(app, "\(lang)_3clearConfirm")
        app.buttons["xmark"].firstMatch.tap(); sleep(1)
        QA.goHome(app)
        // 작품 길게 누르기
        let firstArt = w.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.33))
        firstArt.press(forDuration: 1.5); sleep(1)
        collect(app, "\(lang)_4artMenu")
        w.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.95)).tap(); sleep(1)
        QA.goHome(app)
        // 설정
        app.buttons["gearshape"].tap(); sleep(2)
        collect(app, "\(lang)_5parentGate")
        QA.solveParentGate(app)
        collect(app, "\(lang)_6settings")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_7settings2")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_8settings3")
        app.swipeDown(); app.swipeDown(); sleep(1)
        let sw = app.switches.firstMatch
        if (sw.value as? String) != "1" { sw.switches.firstMatch.tap(); sleep(1) }
        QA.closeSettings(app)
        collect(app, "\(lang)_9homeOn")
        // 따라 그리기 1 (자리: 오른쪽 셋째 줄)
        w.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.54)).tap(); sleep(3)
        collect(app, "\(lang)_10trace")
        QA.goHome(app)
        // 잠긴 세트 → 어른 확인 → 결제 화면
        w.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.70)).tap(); sleep(2)
        QA.solveParentGate(app); sleep(3)
        collect(app, "\(lang)_11paywall")
        app.swipeUp(); sleep(1); collect(app, "\(lang)_12paywall2")
        check(lang: lang)
    }

    func test_ko() { walk("ko", "ko_KR") }
    func test_enUS() { walk("en-US", "en_US") }
}
