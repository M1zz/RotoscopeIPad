//  새 디자인을 모두에게 내는 배포에서 이 파일을 지운다.
//  "미리 써 보기 ▸ 새 디자인"(design.new)을 켜지 않았을 때의 홈: 모든 카드가 한 격자에 놓인다.

import AppIntents
import SwiftUI
import LeeoKit

/// Icon-only home screen: every card sits in one grid. When everything fits
/// the grid fills the screen with no scrolling at all; only when there are
/// more projects than cells does the grid scroll vertically.
struct LegacyHomeView: View {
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
    @State private var coloring: ColoringPicture? = Screenshot.coloring

    /// Everything shown on the home grid, in display order.
    private enum Item: Identifiable {
        case camera            // shoot a new video
        case video             // pick a video from Photos
        case link              // paste a video URL (parent enters it)
        case blank             // 빈 화면: empty white flipbook, no video
        case together          // 같이 그리기: join a work open on a nearby device
        case picture(URL)      // a grown-up's picture to draw over
        case coloring(ColoringPicture)   // 색칠 놀이: tap to fill
        case preset(GuidePreset)
        case project(URL)

        var id: String {
            switch self {
            case .camera: return "camera"
            case .video: return "video"
            case .link: return "link"
            case .blank: return "blank"
            case .together: return "together"
            case .picture(let url): return "picture-\(url.path)"
            case .coloring(let p): return "coloring-\(p.id)"
            case .preset(let p): return "preset-\(p.id)"
            case .project(let url): return url.path
            }
        }
    }

    private var items: [Item] {
        var list: [Item] = [.blank, .together] + pictures.map { .picture($0) }
        if !flipbooksOpen { list += ColoringPicture.all.map { .coloring($0) } }
        if flipbooksOpen {
            if CameraVideoPicker.isAvailable { list.append(.camera) }
            list.append(.video)
            // Remote kill switch: the link card can be hidden without an update.
            if LeeoRemoteFlags.isEnabled(PalangFlag.videoLinkImport) { list.append(.link) }
            // For the youngest, so it comes before the sets to trace.
            list += ColoringPicture.all.map { .coloring($0) }
            list += PresetLibrary.all.map { .preset($0) }
        }
        list += projects.map { .project($0) }
        return list
    }

    private struct GridLayout {
        var columns: Int
        var fitRows: Int      // rows that fit on screen without scrolling
        var cellHeight: CGFloat
    }

    private let cellSpacing: CGFloat = 20
    private let outerPadding: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let all = items
            let layout = gridLayout(for: geo.size)

            if all.count <= layout.columns * layout.fitRows {
                // Everything fits: a fixed grid fills the screen, no scrolling.
                fixedGrid(all, layout: layout)
                    .padding(outerPadding)
                    .frame(width: geo.size.width, height: geo.size.height)
            } else {
                // Too many projects for one screen: same cells, scrolls.
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(),
                                                                 spacing: cellSpacing),
                                             count: layout.columns),
                              spacing: cellSpacing) {
                        ForEach(all) { item in
                            cell(item)
                                .frame(height: layout.cellHeight)
                        }
                    }
                    .padding(outerPadding)
                }
            }
        }
        // Room for the settings gear (top right) so it never sits on a card.
        .padding(.top, 56)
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

    // MARK: - Grid geometry

    /// Fits as many equal cells as the screen allows.
    private func gridLayout(for size: CGSize) -> GridLayout {
        let width = max(size.width - outerPadding * 2, 200)
        let columns = max(2, Int((width + cellSpacing) / (230 + cellSpacing)))
        let cellW = (width - cellSpacing * CGFloat(columns - 1)) / CGFloat(columns)
        let cellH = cellW * 0.72
        let height = max(size.height - outerPadding * 2, 1)
        let fitRows = max(1, Int((height + cellSpacing) / (cellH + cellSpacing)))
        return GridLayout(columns: columns, fitRows: fitRows, cellHeight: cellH)
    }

    /// The no-scroll layout: rows stretch so the cells fill the screen.
    private func fixedGrid(_ all: [Item], layout: GridLayout) -> some View {
        VStack(spacing: cellSpacing) {
            ForEach(0..<layout.fitRows, id: \.self) { row in
                HStack(spacing: cellSpacing) {
                    ForEach(0..<layout.columns, id: \.self) { col in
                        let i = row * layout.columns + col
                        Group {
                            if i < all.count {
                                cell(all[i])
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    // MARK: - Cells

    @ViewBuilder
    private func cell(_ item: Item) -> some View {
        switch item {
        case .camera:
            createCell("camera.fill", tint: .blue, label: "동영상 찍기", locked: !videoAllowed) {
                startVideo { project.shootVideo() }
            }
        case .video:
            createCell("video.fill", tint: .green, label: "사진에서 동영상 가져오기",
                       locked: !videoAllowed) {
                startVideo { project.showPhotoPicker = true }
            }
        case .link:
            createCell("link", tint: .indigo, label: "동영상 링크 열기", locked: !videoAllowed) {
                startVideo { project.showLinkImport = true }
            }
        case .blank:
            blankCell
        case .together:
            TogetherJoinCard(canJoin: canAddProject) {
                VStack(spacing: 10) {
                    Image(systemName: "person.2.wave.2.fill")
                        .font(.system(size: 44))
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.orange))
            }
        case .picture(let url):
            Button {
                if canAddProject() { project.createFromPicture(url, faded: picturesFaded) }
            } label: {
                pictureCard(url)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("그림 위에 그리기"))
        case .coloring(let picture):
            coloringCard(picture)
        case .preset(let preset):
            let locked = !FreeTier.isFree(preset) && !store.gate.allows(FreeTier.premiumPresetKey)
            Button {
                if locked {
                    lock = .presets
                } else if canAddProject() {
                    project.createFromPreset(preset)
                }
            } label: {
                presetCard(preset, locked: locked)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("따라 그리기 \(presetNumber(preset))"))
            .accessibilityValue(locked ? Text("잠김") : Text(verbatim: ""))
        case .project(let dir):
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
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .padding(8)
            .background(Circle().fill(Color.gray))
            .padding(8)
    }

    /// 1-based position of a guide set on the home grid, for VoiceOver.
    private func presetNumber(_ preset: GuidePreset) -> Int {
        (PresetLibrary.all.firstIndex { $0.id == preset.id } ?? 0) + 1
    }

    private func createCell(_ symbol: String, tint: Color, label: LocalizedStringKey,
                            locked: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 44))
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .bold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        .overlay(alignment: .topTrailing) {
            if locked { lockBadge() }
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(locked ? Text("잠김") : Text(verbatim: ""))
    }

    /// 빈 화면: a plain white page with a big plus — a new project that starts
    /// from nothing, just empty pages to draw on.
    private var blankCell: some View {
        Button {
            guard canAddProject() else { return }
            project.createBlank()
            // Teach Siri that starting a blank flipbook is something this app does.
            IntentDonationManager.shared.donate(intent: NewBlankFlipbookIntent())
        } label: {
            ZStack {
                Color.white
                VStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 52, weight: .bold))
                    Image(systemName: "pencil.and.outline")
                        .font(.system(size: 30))
                }
                .foregroundStyle(Color.gray.opacity(0.55))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.gray.opacity(0.45),
                              style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("빈 종이 스케치북 만들기"))
    }

    /// A guide set card: the mid-animation pose on a white page, with a
    /// dashed border and a pencil badge that say "trace me" without words.
    private func presetCard(_ preset: GuidePreset, locked: Bool) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Color.white
                .overlay {
                    if let thumb = preset.thumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                }
            if locked {
                lockBadge()
            } else {
                Image(systemName: "pencil.tip.crop.circle.badge.plus")
                    .font(.system(size: 26))
                    .foregroundStyle(.white, .orange)
                    .padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .strokeBorder(Color.orange.opacity(0.6),
                          style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
    }

    /// A grown-up's picture, the way it will lie on the page, with the
    /// same dashed "draw on me" border and a plus.
    private func pictureCard(_ url: URL) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Color.white
                .overlay {
                    if let image = PictureLibrary.thumbnail(url) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .opacity(picturesFaded ? PictureLibrary.fadedOpacity : 1)
                    }
                }
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(.white, Color.gray.opacity(0.7))
                .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .strokeBorder(Color.gray.opacity(0.45),
                          style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
    }

    private func thumbnail(for dir: URL) -> some View {
        Group {
            if let ui = RotoProject.thumbnail(for: dir) {
                Color.clear
                    .overlay(
                        Image(uiImage: ui)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    )
            } else {
                Image(systemName: "film")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.gray.opacity(0.12))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(Color.primary.opacity(0.12), lineWidth: 1))
    }
}
