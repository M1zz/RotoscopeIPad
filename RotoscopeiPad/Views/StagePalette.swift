import SwiftUI

/// 밤 무대와 하늘색 치마: the app icon's scene, turned into the screen's rules.
/// The dancing kid is the page being drawn, the brown line behind her is the
/// page before it. So:
/// - `sky` marks "here, now" only: the current page, the chosen tool, play.
/// - `ghost` is the page before, showing through.
/// - `stage` is the night stage behind the pictures; `paper` is where you draw.
/// Every color is an asset with light / dark / high-contrast values.
enum Stage {
    static let sky = Color("PalangSky")
    /// Pictures on top of `sky`.
    static let onSky = Color("PalangOnSky")

    static let stage = Color("PalangStage")
    /// A pill or a round button standing on the stage.
    static let stageLight = Color("PalangStageLight")
    /// Pictures on the stage.
    static let stageInk = Color("PalangStageInk")

    static let ghost = Color("PalangGhost")
    static let paper = Color("PalangPaper")

    /// The tool row: light by day, the stage by night.
    static let bar = Color("PalangBar")
    static let barButton = Color("PalangBarButton")
    static let barInk = Color("PalangBarInk")

    /// The home screen's backdrop: the stage, a little lighter where the light falls.
    static var backdrop: some View {
        LinearGradient(colors: [stageLight, stage, stage], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}
