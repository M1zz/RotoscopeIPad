import AppIntents
import SwiftUI

/// Hands a request from an App Intent to the running UI. The intent opens
/// the app; ContentView picks the request up and does it with the same
/// free-tier checks as tapping the card on the home grid.
@MainActor
final class ShortcutRouter: ObservableObject {
    static let shared = ShortcutRouter()

    enum Request: Equatable {
        case newBlankFlipbook
        /// 따라 그리기 세트 하나 (PresetLibrary 폴더 이름)
        case trace(String)
    }

    @Published var pending: Request?
}

/// "Hey Siri, start a blank sketchbook in Palang Book" — opens straight onto a fresh
/// blank page, ready to draw.
/// 사용자가 만든 단축어에 저장되는 이름이라 타입 이름은 바꾸지 않는다.
struct NewBlankFlipbookIntent: AppIntent {
    static let title: LocalizedStringResource = "빈 종이 스케치북 만들기"
    static let description = IntentDescription("팔랑북을 열고 새 빈 종이 스케치북을 바로 시작해요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.pending = .newBlankFlipbook
        return .result()
    }
}

// MARK: - 따라 그리기

/// Siri 가 이름으로 고르는 따라 그리기 세트. 값은 사용자가 만든 단축어에 저장되므로
/// 바꾸지 않는다 — 지금 그림의 폴더 이름은 `presetID` 가 안다.
enum TraceSet: String, AppEnum {
    case ball = "01_ball", bunny = "02_bunny", bird = "03_bird", fish = "04_fish", flower = "05_flower"
    case butterfly = "06_butterfly", car = "07_car", rocket = "08_rocket", frog = "09_frog", pinwheel = "10_pinwheel"

    /// The current art of this set under Presets/ (second edition).
    var presetID: String { rawValue + "_2" }

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("따라 그리기", comment: "Siri: a trace-along guide set")
    )
    static let caseDisplayRepresentations: [TraceSet: DisplayRepresentation] = [
        .ball: DisplayRepresentation(title: LocalizedStringResource("공", comment: "Trace-along set: bouncing ball")),
        .bunny: DisplayRepresentation(title: LocalizedStringResource("토끼", comment: "Trace-along set: hopping bunny")),
        .bird: DisplayRepresentation(title: LocalizedStringResource("새", comment: "Trace-along set: flying bird")),
        .fish: DisplayRepresentation(title: LocalizedStringResource("물고기", comment: "Trace-along set: swimming fish")),
        .flower: DisplayRepresentation(title: LocalizedStringResource("꽃", comment: "Trace-along set: blooming flower")),
        .butterfly: DisplayRepresentation(title: LocalizedStringResource("나비", comment: "Trace-along set: butterfly")),
        .car: DisplayRepresentation(title: LocalizedStringResource("자동차", comment: "Trace-along set: driving car")),
        .rocket: DisplayRepresentation(title: LocalizedStringResource("로켓", comment: "Trace-along set: rocket taking off")),
        .frog: DisplayRepresentation(title: LocalizedStringResource("개구리", comment: "Trace-along set: frog")),
        .pinwheel: DisplayRepresentation(title: LocalizedStringResource("바람개비", comment: "Trace-along set: pinwheel"))
    ]
}

/// "팔랑북에서 토끼 따라 그리기" — 그 세트의 첫 장을 연다. 그리는 일이라 앱을 연다.
/// 홈의 카드를 누를 때와 같은 잠금(잠긴 세트 · 작품 수)을 지킨다.
/// 움직이는 그림은 어른이 설정에서 연다 — 닫혀 있으면 열지 않는다.
struct TraceAlongIntent: AppIntent {
    static let title = LocalizedStringResource("따라 그리기 시작", comment: "Siri: start tracing a guide set")
    static let description = IntentDescription(
        LocalizedStringResource("고른 밑그림 세트를 열어 바로 따라 그려요.", comment: "Siri: trace along description")
    )
    static let openAppWhenRun = true

    @Parameter(title: LocalizedStringResource("따라 그리기", comment: "Siri: a trace-along guide set"),
               requestValueDialog: IntentDialog(LocalizedStringResource("무엇을 따라 그릴까요?", comment: "Siri: asks which set to trace")))
    var drawing: TraceSet

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$drawing) 따라 그리기")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard UserDefaults.standard.bool(forKey: Flipbooks.key) else { throw TraceIntentError.flipbooksClosed }
        ShortcutRouter.shared.pending = .trace(drawing.presetID)
        return .result()
    }
}

enum TraceIntentError: Error, CustomLocalizedStringResourceConvertible {
    case flipbooksClosed
    var localizedStringResource: LocalizedStringResource {
        LocalizedStringResource("따라 그리기는 어른이 설정에서 움직이는 그림을 켜면 쓸 수 있어요.",
                                comment: "Siri: tracing is off until a grown-up turns on flipbooks in Settings")
    }
}

struct PalangShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewBlankFlipbookIntent(),
            phrases: [
                "\(.applicationName)에서 빈 종이 스케치북 열어 줘",
                "\(.applicationName)에서 새 플립북 만들기",
                "\(.applicationName)으로 그림 그리기"
            ],
            shortTitle: "빈 종이 스케치북",
            systemImageName: "pencil.and.outline")
        AppShortcut(
            intent: TraceAlongIntent(),
            phrases: [
                "\(.applicationName)에서 따라 그리기 시작해 줘",
                "\(.applicationName)에서 \(\.$drawing) 따라 그리기",
                "\(.applicationName)으로 \(\.$drawing) 그리기",
                "\(.applicationName)에서 따라 그리기"
            ],
            shortTitle: "따라 그리기",
            systemImageName: "pencil.tip.crop.circle.badge.plus")
    }
}
