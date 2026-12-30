import AppIntents
import SwiftUI
import LeeoKit

/// Icon-only home screen on the night stage, in four rows, each marked by
/// one picture instead of a word:
/// my drawings (new paper first) · coloring · trace-along sets · draw over a video.
/// The last two are flipbooks, which a grown-up opens in Settings.
struct HomeView: View {
    @EnvironmentObject var project: RotoProject
    @EnvironmentObject var store: LeeoStore
    @State private var projects: [URL] = []
    /// Pictures a grown-up added in Settings, to draw over.
    @State private var pictures: [URL] = []
    @AppStorage(PictureLibrary.fadedKey) private var picturesFaded = true
    @State private var lock: LockReason?
    /// Off: just the sketchbook. A grown-up opens flipbooks in Settings.
    @AppStorage(Flipbooks.key) private var flipbooksOpen = true
    /// 색칠 놀이: the picture being colored.
    @State private var coloring: ColoringPicture?

    /// Sizes that follow the screen (iPad either way up, or a phone): the
    /// rows grow to fill the height, so everything is as big as a
    /// small hand could want and no stage is left empty below.
    struct Metrics: Equatable {
        static let rowSpacing: CGFloat = 28
        static let markHeight: CGFloat = 34
        static let markSpacing: CGFloat = 12
        static let bottom: CGFloat = 24
        static let coloring = CGSize(width: 160, height: 120)

        let pad: CGFloat
        let gap: CGFloat
        /// A card in "my drawings": big, and the next one peeks in from the edge.
        let mine: CGSize
        let traceColumns: Int
        let pillHeight: CGFloat

        /// `sets` is how many trace-along cards there are (0 when flipbooks are closed).
        init(size: CGSize, sets: Int) {
            let width = size.width
            let phone = width < 500
            pad = phone ? 16 : 24
            gap = phone ? 12 : 16
            let p = pad, g = gap
            let minPill: CGFloat = phone ? 56 : 76
            let minMine: CGFloat = 112
            // No taller than this, so two cards and a peek of the third still show.
            let maxMine = (width - p * 2) / 2.4 * 0.75

            func traceHeight(_ columns: Int) -> CGFloat {
                let w = (width - p * 2 - g * CGFloat(columns - 1)) / CGFloat(columns)
                let rows = CGFloat((sets + columns - 1) / columns)
                return rows * w * 0.75 + max(rows - 1, 0) * g
            }
            // Everything but the cards: four marks, the coloring row, the space between rows, the bottom.
            let chrome = 4 * (Self.markHeight + Self.markSpacing) + 3 * Self.rowSpacing + Self.bottom
                + Self.coloring.height
            // The fewest columns (the biggest cards) that still leave room for the other rows.
            let fallback = phone ? 3 : 5
            let columns = (2...fallback).first {
                size.height - chrome - traceHeight($0) >= minMine + minPill
            } ?? fallback
            let room = size.height - chrome - traceHeight(columns)

            traceColumns = columns
            pillHeight = min(max(room * 0.22, minPill), 120)
            let h = sets == 0 ? max((width - p * 2) / 3.3, 150) * 0.75
                              : min(max(room - pillHeight, minMine), maxMine)
            mine = CGSize(width: h / 0.75, height: h)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let m = Metrics(size: geo.size, sets: flipbooksOpen ? PresetLibrary.all.count : 0)
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
                    section("pencil.and.scribble", m) { mine(m) }
                    section("paintpalette.fill", m) { coloringRow(m) }
                    if flipbooksOpen {
                        section("pencil.tip.crop.circle.badge.plus", m) { traceGrid(m) }
                        section("movieclapper.fill", m) { videoRow(m) }
                    }
                }
                .padding(.bottom, Metrics.bottom)
            }
        }
        // Room for the settings gear (top right) so it never sits on a card.
        .padding(.top, 64)
        // 피사계 심도: 창이 뜬 동안 홈이 뒤로 물러난다.
        .leeoDepth(lock != nil || project.showLinkImport)
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: RotoProject.projectsDidChange)) { _ in
            reload()
        }
        .sheet(isPresented: $project.showLinkImport) {
            VideoLinkImportSheet()
        }
        .sheet(item: $lock) { reason in
            UnlockSheet(reason: reason)
        }
        .fullScreenCover(item: $coloring) { ColoringView(picture: $0) }
        .fullScreenCover(isPresented: $project.showCameraPicker) {
            CameraVideoPicker(isPresented: $project.showCameraPicker,
                              onPick: { url in project.load(url: url) })
            .ignoresSafeArea()
        }
    }

    private func reload() {
        projects = RotoProject.listProjects()
        pictures = PictureLibrary.list()
    }

    // MARK: - Rows

    /// One row: its picture, then what's in it.
    private func section(_ symbol: String, _ m: Metrics,
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Metrics.markSpacing) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Stage.stageInk)
                .frame(height: Metrics.markHeight)
                .padding(.horizontal, m.pad)
                .accessibilityHidden(true)
            content()
        }
    }

    /// My drawings: new paper, a grown-up's pictures to draw over, then every work.
    /// With flipbooks open it's one row that slides sideways, so the rows
    /// below stay in sight; a sketchbook-only home lets the cards wrap.
    @ViewBuilder
    private func mine(_ m: Metrics) -> some View {
        if flipbooksOpen {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: m.gap) {
                    mineCards.frame(width: m.mine.width, height: m.mine.height)
                }
                .padding(.horizontal, m.pad)
            }
            .frame(height: m.mine.height)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: m.mine.width * 0.8), spacing: m.gap)],
                      spacing: m.gap) {
                mineCards.aspectRatio(4 / 3, contentMode: .fit)
            }
            .padding(.horizontal, m.pad)
        }
    }

    @ViewBuilder
    private var mineCards: some View {
        blankCell
        TogetherJoinCard(canJoin: canAddProject) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(Stage.sky)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Stage.sky, style: StrokeStyle(lineWidth: 3, dash: [8, 6])))
                .contentShape(Rectangle())
        }
        ForEach(pictures, id: \.path) { url in
            Button {
                if canAddProject() { project.createFromPicture(url, faded: picturesFaded) }
            } label: {
                pictureCard(url)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("그림 위에 그리기"))
        }
        ForEach(projects, id: \.path) { dir in
            Button { project.openProject(at: dir) } label: {
                thumbnail(for: dir)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("내 작품"))
            .accessibilityHint(Text("길게 누르면 지울 수 있어요"))
            .contextMenu {
                // Long-press → red trash: into the trash, where a grown-up can bring it back.
                Button(role: .destructive) {
                    RotoProject.moveToTrash([dir])
                } label: {
                    Label("지우기", systemImage: "trash")
                }
            }
        }
    }

    /// Coloring: six pictures for the youngest, open even when flipbooks are closed.
    private func coloringRow(_ m: Metrics) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: m.gap) {
                ForEach(ColoringPicture.all) { picture in
                    coloringCard(picture)
                        .frame(width: Metrics.coloring.width, height: Metrics.coloring.height)
                }
            }
            .padding(.horizontal, m.pad)
        }
    }

    /// Trace along: every guide set. A locked one is dimmed and wears a lock.
    private func traceGrid(_ m: Metrics) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: m.gap), count: m.traceColumns),
                  spacing: m.gap) {
            ForEach(PresetLibrary.all) { preset in
                let locked = !FreeTier.isFree(preset) && !store.gate.allows(FreeTier.premiumPresetKey)
                Button {
                    if locked {
                        lock = .presets
                    } else if canAddProject() {
                        project.createFromPreset(preset)
                    }
                } label: {
                    presetCard(preset, locked: locked)
                        .aspectRatio(4 / 3, contentMode: .fit)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("따라 그리기 \(presetNumber(preset))"))
                .accessibilityValue(locked ? Text("잠김") : Text(verbatim: ""))
            }
        }
        .padding(.horizontal, m.pad)
    }

    /// Draw over a video: shoot one, pick one, or open a link. Three of a kind.
    private func videoRow(_ m: Metrics) -> some View {
        HStack(spacing: m.gap) {
            if CameraVideoPicker.isAvailable {
                videoPill("camera.fill", label: "동영상 찍기") {
                    startVideo { project.shootVideo() }
                }
            }
            videoPill("video.fill", label: "사진에서 동영상 가져오기") {
                startVideo { project.showPhotoPicker = true }
            }
            // Remote kill switch: the link pill can be hidden without an update.
            if LeeoRemoteFlags.isEnabled(PalangFlag.videoLinkImport) {
                videoPill("link", label: "동영상 링크 열기") {
                    startVideo { project.showLinkImport = true }
                }
            }
        }
        .frame(height: m.pillHeight)
        .padding(.horizontal, m.pad)
    }

    private func coloringCard(_ picture: ColoringPicture) -> some View {
        let locked = !store.gate.allows(FreeTier.coloringKey)
        return ColoringCard(picture: picture, locked: locked) {
            if locked { lock = .coloring } else { coloring = picture }
        }
    }

    // MARK: - Free tier

    /// The free video import is still unused (or everything is unlocked).
    private var videoAllowed: Bool {
        store.gate.evaluate(FreeTier.videoImportKey,
                            current: FreeTier.videoImportsUsed).isAllowed
    }

    /// Room for one more saved work; otherwise brings up the unlock sheet.
    private func canAddProject() -> Bool {
        if store.gate.evaluate(FreeTier.projectKey, current: projects.count).isAllowed {
            return true
        }
        lock = .projects
        return false
    }

    private func startVideo(_ open: () -> Void) {
        guard videoAllowed else { lock = .video; return }
        if canAddProject() { open() }
    }

    private func lockBadge() -> some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Stage.stageInk)
            .padding(8)
            .background(Circle().fill(Stage.stage))
            .padding(6)
    }

    /// 1-based position of a guide set on the home grid, for VoiceOver.
    private func presetNumber(_ preset: GuidePreset) -> Int {
        (PresetLibrary.all.firstIndex { $0.id == preset.id } ?? 0) + 1
    }

    private func videoPill(_ symbol: String, label: LocalizedStringKey,
                           action: @escaping () -> Void) -> some View {
        let locked = !videoAllowed
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(locked ? 0.5 : 1)
        }
        .buttonStyle(StripButtonStyle(fill: Stage.stageLight, ink: Stage.stageInk))
        .overlay(alignment: .trailing) {
            if locked { lockBadge() }
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(locked ? Text("잠김") : Text(verbatim: ""))
    }

    /// 새 종이: a sky outline with a big plus. A new work that starts from
    /// nothing, just an empty page to draw on.
    private var blankCell: some View {
        Button {
            guard canAddProject() else { return }
            project.createBlank()
            // Teach Siri that starting a blank flipbook is something this app does.
            IntentDonationManager.shared.donate(intent: NewBlankFlipbookIntent())
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 52, weight: .bold))
                .foregroundStyle(Stage.sky)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Stage.sky, lineWidth: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("빈 종이 스케치북 만들기"))
    }

    /// A guide set card: the mid-animation pose on white paper.
    private func presetCard(_ preset: GuidePreset, locked: Bool) -> some View {
        Stage.paper
            .overlay {
                if let thumb = preset.thumbnail {
                    Image(uiImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(locked ? 0.5 : 1)
            .overlay(alignment: .bottomTrailing) {
                if locked { lockBadge() }
            }
    }

    /// A grown-up's picture, the way it will lie on the page, with a plus:
    /// "start a new drawing on me".
    private func pictureCard(_ url: URL) -> some View {
        Stage.paper
            .overlay {
                if let image = PictureLibrary.thumbnail(url) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .opacity(picturesFaded ? PictureLibrary.fadedOpacity : 1)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Stage.stageInk)
                    .padding(8)
                    .background(Circle().fill(Stage.stage))
                    .padding(6)
            }
    }

    private func thumbnail(for dir: URL) -> some View {
        Group {
            if let ui = RotoProject.thumbnail(for: dir) {
                Stage.paper
                    .overlay(
                        Image(uiImage: ui)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    )
            } else {
                Image(systemName: "film")
                    .font(.system(size: 44))
                    .foregroundStyle(Stage.stage.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Stage.paper)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
