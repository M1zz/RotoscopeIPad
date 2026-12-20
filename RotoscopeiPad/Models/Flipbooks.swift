import Foundation

/// 움직이는 그림(동영상 · 따라 그리기 — 여러 장을 그려 재생하는 것).
/// 처음부터 켜져 있고, 어른이 설정에서 끄면 아이에게는 빈 종이 스케치북만 보인다.
@MainActor
enum Flipbooks {
    static let key = "flipbooksOpen"

    /// On out of the box: tracing and videos are what the App Store shows first.
    /// Only the default — a choice already on this iPad stays. Call once, before any view reads it.
    static func openByDefault(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: [key: true])
    }
}
