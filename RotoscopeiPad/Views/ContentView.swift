import SwiftUI
import LeeoKit
import TipKit

/// Icon-only UI for pre-readers: no text anywhere.
/// Each thing has its own place: tools on top, paints down the side,
/// the paper in the middle, and the pages along the bottom.
struct ContentView: View {
    @EnvironmentObject var project: RotoProject
    @EnvironmentObject var store: LeeoStore
    @State private var lock: LockReason?
    @State private var showGiftShot = false
    @State private var showDone = false
    /// The trash asks first: a big O to wipe the page, a big X to keep it.
    @State private var askClear = false
    @AppStorage(Flipbooks.key) private var flipbooksOpen = false
    /// The stamps a grown-up picked in Settings (at most 10).
    @AppStorage(StampShape.storageKey) private var stampIDs = StampShape.starterIDs
    private var stamps: [StampShape] { StampShape.chosen(stampIDs) }
    @State private var restoredLastProject = false
    @State private var showPageFlash = false
    @State private var pageFlashTask: Task<Void, Never>?
    @State private var showTransport = true
    @State private var showSupport = false
    @State private var showOnboarding = false
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    /// The stamps to choose from, opened by the stamp tool.
    @State private var showStamps = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// iPhone (and a narrow iPad window): smaller buttons, tools in two rows.
    private var isCompact: Bool { sizeClass == .compact }
    private let nextPageTip = NextPageTip()
    @ObservedObject private var shortcuts = ShortcutRouter.shared
    private let dubTip = DubTip()
    /// 설정 ▸ 앞으로 만들 기능 ▸ 새 디자인. 꺼져 있으면 지금 화면(Legacy…)을 보인다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    var body: some View {
        screen
        // Settings gear, shown on the home screen so it never covers the canvas.
        .overlay(alignment: .topTrailing) { settingsGear }
        .sheet(isPresented: $showSupport) {
            RotoscopeiPadSupportView()
        }
        .fullScreenCover(isPresented: $showOnboarding,
                         onDismiss: { hasSeenOnboarding = true }) {
            FirstRunOnboardingView(hasSeenOnboarding: $hasSeenOnboarding)
        }
        .onChange(of: hasSeenOnboarding) { _, seen in
            if seen { showOnboarding = false }
        }
        .onReceive(shortcuts.$pending.compactMap { $0 }) { request in
            handleShortcut(request)
        }
        .sheet(isPresented: $project.showPhotoPicker) {
            PhotosVideoPicker(isPresented: $project.showPhotoPicker,
                              onPick: { url in project.load(url: url) })
            .ignoresSafeArea()
        }
        .sheet(item: $lock) { reason in
            UnlockSheet(reason: reason)
        }
        .sheet(isPresented: $showGiftShot) { giftShot }
        .onChange(of: project.recordingLimitReached) { _, reached in
            guard reached else { return }
            project.recordingLimitReached = false
            lock = .recording
        }
        // Saving or recording didn't work: say so, and show the way to Settings.
        .alert(Text("어른에게 보여 주세요"),
               isPresented: Binding(get: { project.trouble != nil },
                                    set: { if !$0 { project.trouble = nil } }),
               presenting: project.trouble) { trouble in
            if trouble.isPermission, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("설정 열기") { openURL(url) }
            }
            Button("닫기", role: .cancel) {}
        } message: { trouble in
            Text(verbatim: trouble.message)
        }
        .overlay { pageFlashOverlay }
        .overlay { exportOverlay }
        .overlay { clearAskOverlay }
        .onChange(of: project.currentFrame) {
            guard project.isOpen, !project.isPlaying else { return }
            flashPageNumber()
        }
        .onAppear(perform: restoreOnLaunch)
        // Drawing: the whole screen is the page — no status bar, and a stroke
        // near the bottom edge doesn't throw the kid out of the app.
        .statusBarHidden(project.isOpen)
        .defersSystemGestures(on: project.isOpen ? .bottom : [])
    }

    /// The editor while a work is open, the home grid otherwise.
    private var screen: some View {
        VStack(spacing: 0) {
            if project.isOpen, !newDesign {
                LegacyEditorView(askClear: $askClear, showTransport: $showTransport,
                                 nextPageTip: nextPageTip, dubTip: dubTip,
                                 onNext: nextPage, onExport: runExport)
            } else if project.isOpen {
                toolbar
                HStack(spacing: 0) {
                    canvasArea
                    colorRail
                }
                // A sketchbook is one page: nothing to turn or play.
                if showsTransport {
                    PageStrip(compact: isCompact, nextTip: nextPageTip, onNext: nextPage) {
                        withAnimation { showTransport = false }
                    }
                }
            } else if newDesign {
                HomeView()
            } else {
                LegacyHomeView()
            }
        }
        .background {
            if newDesign {
                if project.isOpen { Stage.bar.ignoresSafeArea() } else { Stage.backdrop }
            }
        }
    }

    private var showsTransport: Bool { showTransport && !project.isSketchbook }

    @ViewBuilder
    private var settingsGear: some View {
        if !project.isOpen, !newDesign {
            // 지금 홈의 톱니바퀴 (새 디자인을 켜지 않았을 때).
            Button { showSupport = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("설정"))
            .padding(.trailing, 16)
            .padding(.top, 8)
        } else if !project.isOpen {
            Button { showSupport = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 24))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(StripButtonStyle(fill: Stage.stageLight, ink: Stage.stageInk))
            .accessibilityLabel(Text("설정"))
            .padding(.trailing, 16)
            .padding(.top, 8)
        }
    }

    /// Debug-only gift review screenshot (`-ScreenshotGift`).
    @ViewBuilder
    private var giftShot: some View {
        if let gift = store.gift, let price = Screenshot.giftPrice {
            NavigationStack { LeeoGiftView<RotoscopeiPadSpec>(previewPrice: price, gift: gift) }
        }
    }

    /// Come back right where you left off — once per launch.
    private func restoreOnLaunch() {
        guard !restoredLastProject else { return }
        restoredLastProject = true
        #if DEBUG
        // Store screenshots of the home grid (scripts/capture_screenshots.sh).
        if ProcessInfo.processInfo.arguments.contains("-ScreenshotHome") { return }
        // A fresh sketchbook, shaped to this screen (`-ScreenshotSketchbook`).
        if ProcessInfo.processInfo.arguments.contains("-ScreenshotSketchbook") {
            project.createBlank()
            // `-ScreenshotTool 지우개` starts on that tool (store shots of each tool's color).
            if let name = UserDefaults.standard.string(forKey: "ScreenshotTool"),
               let tool = ToolMode(rawValue: name) {
                project.tool = tool
                // The stamp tool's shapes, open (`-ScreenshotTool 도장`).
                showStamps = tool == .stamp
            }
            return
        }
        // Settings, past the grown-up check (`-ScreenshotSettings`).
        if Screenshot.settings {
            showSupport = true
            return
        }
        #endif
        if Screenshot.paywallPrice != nil {
            lock = .general
            return
        }
        if Screenshot.giftPrice != nil {
            showGiftShot = true
            return
        }
        let saved = RotoProject.listProjects()
        // First run: a short picture guide. Anyone who already has works
        // knows the app, so they never see it.
        // The guide is about flipbooks; a sketchbook needs none.
        if saved.isEmpty, !hasSeenOnboarding, flipbooksOpen {
            showOnboarding = true
        } else if !hasSeenOnboarding {
            hasSeenOnboarding = true
        }
        if let last = saved.first {
            project.openProject(at: last)
        }
    }

    // MARK: - Canvas

    private var canvasArea: some View {
        ZStack(alignment: .bottomTrailing) {
            // Around a page that isn't the screen's shape: the desk, in the tool row's color.
            CanvasView()
                .background(Stage.bar)
                // With no play bar below, the page runs to the bottom edge.
                .ignoresSafeArea(.container, edges: showsTransport ? [] : .bottom)

            // Bring the hidden play bar back.
            if !showTransport, !project.isSketchbook {
                Button {
                    withAnimation { showTransport = true }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 24, weight: .bold))
                        .frame(width: 64, height: 44)
                }
                .buttonStyle(StripButtonStyle(fill: Stage.stage, ink: Stage.stageInk))
                .accessibilityLabel(Text("재생 막대 보이기"))
                .padding(14)
            }
        }
    }

    // MARK: - Page flash: big "4 / 32" in the middle when turning pages

    private func flashPageNumber() {
        pageFlashTask?.cancel()
        withAnimation(.easeOut(duration: 0.1)) { showPageFlash = true }
        pageFlashTask = Task {
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) { showPageFlash = false }
        }
    }

    @ViewBuilder
    private var pageFlashOverlay: some View {
        if showPageFlash {
            Text(verbatim: ltrIsolated("\(project.currentFrame + 1)\u{2009}/\u{2009}\(project.frameCount)"))
                .font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 36)
                .padding(.vertical, 20)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Toolbar
    // Left to right, by what the kid means to do: leave (home) · draw, move,
    // wipe, stamp · how thick · then, on the far side, voice · keep · play.
    // The paints are down the side (colorRail), the pages along the bottom.

    private var toolbar: some View {
        // One row whenever it fits (every iPad); a phone gets two.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Bar.gap) {
                homeButton
                Spacer().frame(width: Bar.gap)
                drawTools
                Spacer(minLength: Bar.gap)
                moveTools
                togetherButton
            }
            VStack(spacing: Bar.gap) {
                HStack(spacing: Bar.gap) {
                    homeButton
                    Spacer(minLength: Bar.gap)
                    moveTools
                    togetherButton
                }
                HStack(spacing: Bar.gap) { drawTools }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Stage.bar.ignoresSafeArea(edges: .top))
    }

    /// 같이 그리기: lights up green while another device is drawing along.
    private var togetherButton: some View {
        TogetherHostButton { connected in
            Image(systemName: connected ? "person.2.fill" : "person.2")
                .modifier(ToolIcon())
                .foregroundStyle(connected ? Color.green : Stage.barInk)
        }
        .buttonStyle(ToolStyle())
        .accessibilityShowsLargeContentViewer()
    }

    private var homeButton: some View {
        iconButton("house.fill", label: "홈으로") { project.goHome() }
    }

    /// Draw, move and wipe, the stamp, then the size of the line.
    /// Wiping the whole page hides behind a long press on the eraser,
    /// so a stray tap never clears a drawing.
    @ViewBuilder
    private var drawTools: some View {
        toolButton("paintbrush.pointed.fill", selected: project.tool == .brush, label: "붓") {
            project.tool = .brush
        }
        toolButton("hand.point.up.left.fill", selected: project.tool == .move, label: "옮기기") {
            project.tool = .move
        }
        toolButton("eraser.fill", selected: project.tool == .erase, label: "지우개") {
            project.tool = .erase
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in
            withAnimation(.snappy) { askClear = true }
        })
        .accessibilityAction(named: Text("이 장 모두 지우기")) {
            withAnimation(.snappy) { askClear = true }
        }
        if !stamps.isEmpty { stampTool }
        Spacer().frame(width: Bar.gap)
        sizeDots
    }

    /// Voice, the video behind the drawing, keep, and play: the one sky button.
    @ViewBuilder
    private var moveTools: some View {
        if !project.isSketchbook {
            backgroundButton
            dubButton
        }
        exportButton
        if !project.isSketchbook { playButton }
    }

    /// The size of what the kid is drawing: stamp sizes while stamping.
    @ViewBuilder
    private var sizeDots: some View {
        if project.tool == .stamp {
            ForEach(RotoProject.stampSizePresets, id: \.self) { stampSizeDot($0) }
        } else {
            ForEach(RotoProject.widthPresets, id: \.name) { sizeDot($0.value) }
        }
    }

    // MARK: - Paints: ten colors down the side

    private var colorRail: some View {
        let palette = RotoProject.palette
        let half = (palette.count + 1) / 2
        let gap: CGFloat = isCompact ? 10 : 12
        // One column; two when the screen is too short for ten (a phone on its side).
        return ViewThatFits(in: .vertical) {
            VStack(spacing: gap) { ForEach(palette, id: \.self) { colorDot($0) } }
            HStack(alignment: .top, spacing: gap) {
                VStack(spacing: gap) { ForEach(palette.prefix(half), id: \.self) { colorDot($0) } }
                VStack(spacing: gap) { ForEach(palette.dropFirst(half), id: \.self) { colorDot($0) } }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxHeight: .infinity)
        .background(Stage.bar)
    }

    // MARK: - Stamps: the stamp tool shows the shapes, one tap picks one

    /// Shows the stamp in hand. A tap takes up the stamp and opens the shapes.
    private var stampTool: some View {
        let selected = project.tool == .stamp
        // The glyph is drawn in ink (not the paint), so a white stamp still shows.
        let ink = selected || colorScheme == .light ? "14122E" : "E6E4FA"
        return Button {
            project.tool = .stamp
            showStamps = true
        } label: {
            StampGlyph(shape: stamps.contains(project.stampShape) ? project.stampShape : stamps[0],
                       colorHex: ink)
                .frame(width: Bar.button(isCompact) * 0.5, height: Bar.button(isCompact) * 0.5)
                .frame(width: Bar.button(isCompact), height: Bar.button(isCompact))
        }
        .buttonStyle(selected ? ToolStyle.chosen : ToolStyle())
        .accessibilityLabel(Text("도장 고르기"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .popover(isPresented: $showStamps) {
            stampGrid
                .padding(14)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(Stage.bar)
        }
    }

    /// Two rows, like a box of stamps.
    private var stampGrid: some View {
        let half = (stamps.count + 1) / 2
        return Grid(horizontalSpacing: Bar.gap, verticalSpacing: Bar.gap) {
            GridRow { ForEach(stamps.prefix(half)) { stampButton($0) } }
            GridRow { ForEach(stamps.dropFirst(half)) { stampButton($0) } }
        }
    }

    private func stampButton(_ shape: StampShape) -> some View {
        let selected = project.tool == .stamp && project.stampShape == shape
        let side = Bar.button(isCompact)
        return Button {
            project.stampShape = shape
            project.tool = .stamp
            showStamps = false
        } label: {
            StampGlyph(shape: shape, colorHex: project.brushColorHex)
                .frame(width: side * 0.6, height: side * 0.6)
                .frame(width: side, height: side)
        }
        .buttonStyle(selected ? ToolStyle.chosen : ToolStyle())
        .accessibilityLabel(shape.accessibilityName)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A stamp size among the size dots.
    private func stampSizeDot(_ value: Double) -> some View {
        let selected = abs(project.stampSize - value) < 0.001
        return sizeButton(diameter: 6 + value * 60, selected: selected) { project.stampSize = value }
            .accessibilityLabel(Self.stampSizeLabel(value))
    }

    /// "Wipe this page?" without words: the trash, then O (yes) and X (no).
    @ViewBuilder
    private var clearAskOverlay: some View {
        if askClear {
            ZStack {
                Color.black.opacity(0.6)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.snappy) { askClear = false } }
                VStack(spacing: 32) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                    HStack(spacing: 40) {
                        answerButton("circle", fill: Stage.sky, ink: Stage.onSky, label: "지우기") {
                            project.clearCurrentMask()
                        }
                        answerButton("xmark", fill: Stage.stageLight, ink: .white, label: "닫기") {}
                    }
                }
            }
            .transition(.opacity)
        }
    }

    private func answerButton(_ symbol: String, fill: Color, ink: Color, label: LocalizedStringKey,
                              action: @escaping () -> Void) -> some View {
        Button {
            action()
            withAnimation(.snappy) { askClear = false }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 64, weight: .black))
                .foregroundStyle(ink)
                .frame(width: 130, height: 130)
                .background(Circle().fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private var dubButton: some View {
        // Dub: animation plays once while the mic records the kid.
        Button {
            dubTip.invalidate(reason: .actionPerformed)
            if project.isRecording {
                project.stopPlayback()
            } else {
                project.startDubbing(limit: FreeTier.recordingLimit(hasPro: store.hasPro))
            }
        } label: {
            Image(systemName: project.isRecording ? "stop.fill" : "mic.fill")
                .modifier(ToolIcon())
                // A voice is already there: a check, not a color.
                .overlay(alignment: .topTrailing) {
                    if project.hasAudio && !project.isRecording {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .padding(4)
                    }
                }
        }
        // Red means only one thing here: the mic is listening.
        .buttonStyle(project.isRecording ? ToolStyle(fill: Color("PalangRecording"), ink: .white) : ToolStyle())
        .accessibilityLabel(project.isRecording ? Text("녹음 멈추기") : Text("목소리 녹음"))
        .accessibilityValue(project.hasAudio && !project.isRecording ? Text("녹음 있음") : Text(verbatim: ""))
        .accessibilityShowsLargeContentViewer()
        .popoverTip(dubTip, arrowEdge: .top)
    }

    private var playButton: some View {
        Button { project.togglePlayback() } label: {
            Image(systemName: project.isPlaying ? "pause.fill" : "play.fill")
                .modifier(ToolIcon(wide: true))
        }
        .buttonStyle(ToolStyle(fill: Stage.sky, ink: Stage.onSky, capsule: true))
        .keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel(project.isPlaying ? Text("일시정지") : Text("재생"))
        .accessibilityShowsLargeContentViewer()
    }

    @ViewBuilder
    private var backgroundButton: some View {
        // Hide the video background: play/export only the drawing.
        if project.hasVideo {
            Button { project.toggleHideBackground() } label: {
                Image(systemName: project.hideBackground
                      ? "video.slash.fill" : "video.fill")
                    .modifier(ToolIcon())
            }
            .buttonStyle(ToolStyle())
            .accessibilityLabel(project.hideBackground
                                ? Text("동영상 배경 보이기") : Text("동영상 배경 숨기기"))
        }
    }

    private var exportButton: some View {
        Button { runExport() } label: {
            Image(systemName: "square.and.arrow.down.fill")
                .modifier(ToolIcon())
        }
        .buttonStyle(ToolStyle())
        .disabled(project.isExporting)
        .accessibilityLabel(Text("사진 앱에 저장"))
        .accessibilityInputLabels([Text("저장"), Text("사진 앱에 저장")])
        .accessibilityShowsLargeContentViewer()
    }

    private func iconButton(_ symbol: String, label: LocalizedStringKey,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .modifier(ToolIcon())
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel(Text(label))
        .accessibilityShowsLargeContentViewer()
    }

    private func toolButton(_ symbol: String, selected: Bool, label: LocalizedStringKey,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .modifier(ToolIcon())
        }
        .buttonStyle(selected ? ToolStyle.chosen : ToolStyle())
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }

    private func colorDot(_ hex: String) -> some View {
        let selected = project.brushColorHex == hex
            && (project.tool == .brush || project.tool == .stamp)
        let side = Bar.paint(isCompact)
        return Circle()
            .fill(Color(rgbHex: hex))
            .frame(width: side, height: side)
            .overlay(Circle().stroke(Stage.barInk.opacity(0.45), lineWidth: 1.5))
            // The chosen paint wears a ring.
            .overlay(
                Circle().stroke(Stage.barInk, lineWidth: selected ? 3 : 0)
                    .padding(-5)
            )
            .contentShape(Rectangle().inset(by: -6))
            .onTapGesture {
                project.brushColorHex = hex
                // Picking a color means "draw" — always back to the pen.
                project.tool = .brush
            }
            // A bare circle with a tap gesture: tell VoiceOver it's a button.
            .accessibilityElement()
            .accessibilityLabel(Self.colorName(hex))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func sizeDot(_ value: Double) -> some View {
        // The hand has no size: no dot is lit while moving shapes.
        let selected = nearlyEqual(project.brushWidth, value) && project.tool != .move
        return sizeButton(diameter: 8 + value * 500, selected: selected) { project.brushWidth = value }
            .accessibilityLabel(Self.brushSizeLabel(value))
    }

    /// A dot as big as the line it draws; the chosen one sits on sky.
    private func sizeButton(diameter: Double, selected: Bool, action: @escaping () -> Void) -> some View {
        let cell = Bar.cell(isCompact)
        return Button(action: action) {
            Circle()
                .fill(selected ? Stage.onSky : Stage.barInk)
                .frame(width: diameter, height: diameter)
                .frame(width: cell, height: cell)
                .background(Circle().fill(selected ? Stage.sky : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - VoiceOver names
    // The screen has no words for pre-readers, so every icon needs a spoken one.

    static func colorName(_ hex: String) -> Text {
        switch hex {
        case "FF3B30": return Text("빨강")
        case "FF9500": return Text("주황")
        case "FFCC00": return Text("노랑")
        case "34C759": return Text("초록")
        case "007AFF": return Text("파랑")
        case "3A3FBF": return Text("남색")
        case "AF52DE": return Text("보라")
        case "FF2D55": return Text("분홍")
        case "FFFFFF": return Text("흰색")
        case "000000": return Text("검정")
        default:       return Text(verbatim: "#\(hex)")
        }
    }

    /// Brush presets are ordered thin → thick.
    static func brushSizeLabel(_ value: Double) -> Text {
        switch RotoProject.widthPresets.firstIndex(where: { abs($0.value - value) < 0.0005 }) {
        case 0:  return Text("가는 붓")
        case 1:  return Text("보통 붓")
        default: return Text("굵은 붓")
        }
    }

    /// Stamp sizes are ordered small → big.
    static func stampSizeLabel(_ value: Double) -> Text {
        switch RotoProject.stampSizePresets.firstIndex(where: { abs($0 - value) < 0.001 }) {
        case 0:  return Text("작은 도장")
        case 1:  return Text("중간 도장")
        default: return Text("큰 도장")
        }
    }

    private func nearlyEqual(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0005 }

    // MARK: - Pages (PageStrip.swift)

    private func nextPage() {
        nextPageTip.invalidate(reason: .actionPerformed)
        project.step(by: 1)
        Task { await DubTip.turnedPage.donate() }
    }

    // MARK: - Shortcuts (App Intents)

    /// Does what the Siri / Shortcuts action asked, the same way the home
    /// grid would — including the free-tier limit on saved works.
    private func handleShortcut(_ request: ShortcutRouter.Request) {
        shortcuts.pending = nil
        // Launched by the shortcut: don't let the launch restore reopen the
        // last work on top of the new one.
        restoredLastProject = true
        guard !project.isExporting, !project.isRecording else { return }
        switch request {
        case .newBlankFlipbook:
            showSupport = false
            if project.isOpen { project.goHome() }
            let saved = RotoProject.listProjects().count
            guard store.gate.evaluate(FreeTier.projectKey, current: saved).isAllowed else {
                lock = .projects
                return
            }
            project.createBlank()
        case .trace(let id):
            showSupport = false
            if project.isOpen { project.goHome() }
            guard flipbooksOpen, let preset = PresetLibrary.preset(id: id) else { return }
            guard FreeTier.isFree(preset) || store.gate.allows(FreeTier.premiumPresetKey) else {
                lock = .presets
                return
            }
            let saved = RotoProject.listProjects().count
            guard store.gate.evaluate(FreeTier.projectKey, current: saved).isAllowed else {
                lock = .projects
                return
            }
            project.createFromPreset(preset)
        }
    }

    // MARK: - Export overlay (progress + big checkmark, no words)

    @ViewBuilder
    private var exportOverlay: some View {
        if project.isExporting {
            ZStack {
                Color.black.opacity(0.45).ignoresSafeArea()
                VStack(spacing: 24) {
                    Image(systemName: "film")
                        .font(.system(size: 64))
                        .foregroundStyle(.white)
                    ProgressView(value: project.exportProgress)
                        .frame(width: 280)
                        .scaleEffect(y: 2)
                        .tint(Stage.sky)
                }
            }
        } else if showDone {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 140))
                .foregroundStyle(Stage.onSky, Stage.sky)
                .shadow(radius: 8)
                .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }

    // MARK: - Export

    private func runExport() {
        project.isExporting = true
        project.exportProgress = 0

        // One button, one result: an mp4 saved into Photos.
        let opts = Exporter.Options(writePNGSequence: false,
                                    writeProRes: false,
                                    saveToPhotos: true,
                                    endCard: !store.hasPro)
        let exporter = Exporter(project: project)

        Task {
            do {
                if project.isSketchbook {
                    // One page: a picture, not a movie.
                    try await exporter.savePicture()
                } else {
                    _ = try await exporter.export(options: opts) { p in
                        project.exportProgress = p
                    }
                }
                // A finished flipbook in Photos is what this app is for. The count
                // feeds "Enjoying Palang Book?", which is only ever asked in
                // Settings, after the grown-up check — never to the kid here.
                LeeoEngagement.shared.registerSignificantEvent()
                // 허브 품질 탭의 '핵심 기능' 칸 (docs/usage-spec.json 의 coreAction)
                LeeoAnalyticsCenter.track(.custom(name: "flipbook_saved", parameters: [:]))
                withAnimation(reduceMotion ? .easeOut : .bouncy) { showDone = true }
                // 큰 체크 표시가 보이지 않는 사람에게도 끝났다고 알린다.
                AccessibilityNotification.Announcement(String(localized: "사진 앱에 저장했어요")).post()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                withAnimation { showDone = false }
            } catch {
                project.trouble = .init(savingFailed: error)
            }
            project.isExporting = false
        }
    }
}

/// One measure for the whole tool row, so every button lines up.
private enum Bar {
    static let gap: CGFloat = 6
    /// A tool button: a square, big enough for a small finger.
    static func button(_ compact: Bool) -> CGFloat { compact ? 44 : 56 }
    /// A size dot's cell.
    static func cell(_ compact: Bool) -> CGFloat { compact ? 40 : 48 }
    /// A paint on the rail.
    static func paint(_ compact: Bool) -> CGFloat { compact ? 30 : 40 }
}

/// A tool row icon: one fixed size per device, so every button matches.
/// `wide` is for the one button that matters most (play).
private struct ToolIcon: ViewModifier {
    var wide = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let compact = sizeClass == .compact
        let side = Bar.button(compact)
        content
            .font(.system(size: compact ? (wide ? 24 : 20) : (wide ? 32 : 26)))
            .frame(width: wide ? side * 1.6 : side, height: side)
    }
}

/// Every tool row button: a rounded block exactly its icon's size.
/// The chosen tool (and play) is sky; with Increase Contrast on, the chosen
/// one also wears a dark ring, so it doesn't lean on color alone.
private struct ToolStyle: ButtonStyle {
    var fill: Color = Stage.barButton
    var ink: Color = Stage.barInk
    var chosen = false
    var capsule = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast

    static let chosen = ToolStyle(fill: Stage.sky, ink: Stage.onSky, chosen: true)

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: capsule ? 100 : 14, style: .continuous)
        configuration.label
            .foregroundStyle(ink)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(Stage.barInk, lineWidth: chosen && contrast == .increased ? 3 : 0))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}
