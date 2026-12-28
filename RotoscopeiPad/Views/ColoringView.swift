import SwiftUI
import AVFoundation
import UIKit

/// 색칠 놀이: 가장 어린 아이의 그림 그리기. 물감을 고르고 칸을 톡 누르면 누른 자리에서
/// 색이 번진다. 다 칠하면 그림이 살아 움직이고, 화살표를 누르면 다음 그림이 나온다.
/// 틀린 색도, 지울 것도 없다 — 칠한 칸은 다른 색으로 다시 칠하면 된다.
struct ColoringView: View {
    @StateObject private var table: ColoringTable
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(picture: ColoringPicture) {
        _table = StateObject(wrappedValue: ColoringTable(picture: picture))
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
            layout {
                paper
                paints(wide: wide, size: geo.size)
            }
            .padding(16)
            .padding(.top, wide ? 0 : 64)
            .padding(.leading, wide ? 64 : 0)
        }
        .background(Color(rgbHex: "E6E0F2").ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            roundButton("house.fill", label: "홈으로", side: 56) { dismiss() }
                .padding(12)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear { table.sounds.start() }
        .onDisappear { table.sounds.stop() }
    }

    // MARK: - The page

    private var paper: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                table.draw(ctx, size: size, now: timeline.date.timeIntervalSinceReferenceDate, calm: reduceMotion)
            }
        }
        .overlay {
            TapPad(label: "그림판") { id, phase, point, size in table.touch(id, phase, point, in: size) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color(rgbHex: "6A5A9A").opacity(0.22), radius: 0, y: 6)
        .overlay(alignment: .bottomTrailing) {
            if table.isFinished {
                roundButton("arrow.right", label: "다음 그림", side: 88) { table.turnPage() }
                    .padding(20)
                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
            }
        }
        .animation(.bouncy, value: table.isFinished)
        // A picture never mirrors in Arabic.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func roundButton(_ symbol: String, label: LocalizedStringKey, side: CGFloat,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: side * 0.45, weight: .bold))
                .foregroundStyle(Stage.onSky)
                .frame(width: side, height: side)
                .background(Circle().fill(Stage.sky))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    // MARK: - Six paints

    private func paints(wide: Bool, size: CGSize) -> some View {
        let columns = wide ? 2 : 3
        let room = wide ? min((size.height - 32) / 3, size.width * 0.13) : min((size.width - 32) / 3, size.height * 0.13)
        let side = min(max(room - 20, 48), 104)
        return Grid(horizontalSpacing: 20, verticalSpacing: 20) {
            ForEach(0..<6 / columns, id: \.self) { row in
                GridRow {
                    ForEach(0..<columns, id: \.self) { paint(row * columns + $0, side: side) }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: wide ? nil : .infinity, maxHeight: wide ? .infinity : nil)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(rgbHex: "F3E3C6")))
    }

    private func paint(_ i: Int, side: CGFloat) -> some View {
        let selected = table.paint == i
        return Button { table.pick(i) } label: {
            Circle()
                .fill(ColoringPaint.color(i))
                .overlay(alignment: .topLeading) {
                    Ellipse().fill(.white.opacity(0.45))
                        .frame(width: side * 0.26, height: side * 0.15)
                        .rotationEffect(.degrees(-30))
                        .offset(x: side * 0.2, y: side * 0.17)
                }
                .overlay(Circle().strokeBorder(.black.opacity(0.14), lineWidth: 4))
                .frame(width: side, height: side)
                .padding(8)
                .overlay {
                    if selected { Circle().strokeBorder(ColoringPaint.ink, lineWidth: 5) }
                }
                .scaleEffect(selected ? 1.06 : 0.92)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .bouncy(duration: 0.35, extraBounce: 0.2), value: selected)
        .accessibilityLabel(ColoringPaint.name(i))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - What happens on the page

@MainActor
final class ColoringTable: ObservableObject {
    /// One area's paint, and the wash still spreading over it.
    private struct Wash {
        var paint: Int?
        var before: Int?
        var from = CGPoint.zero      // picture coordinates
        var at = -Double.infinity
    }
    private struct Splash {
        var at: Double, from: CGPoint, paint: Int, count: Int, speed: Double
    }

    @Published private(set) var picture: ColoringPicture
    @Published private(set) var paint = 0
    @Published private(set) var isFinished = false

    let sounds = ColoringSounds()
    private let shelf: ColoringShelf
    private var washes: [Wash]
    private var splashes: [Splash] = []
    private var aliveAt = Double.infinity
    private var hopAt = -Double.infinity
    private var touchedAt = Date.timeIntervalSinceReferenceDate
    private var fingers: [ObjectIdentifier: Int] = [:]
    private static let spread = 0.6

    init(picture: ColoringPicture, shelf: ColoringShelf? = nil) {
        let shelf = shelf ?? .shared
        self.picture = picture
        self.shelf = shelf
        washes = shelf.paints(for: picture).map { Wash(paint: $0) }
        isFinished = shelf.isFinished(picture)
        if isFinished { aliveAt = Date.timeIntervalSinceReferenceDate }
    }

    /// The paints on the page now, the paper last.
    var paints: [Int?] { washes.map(\.paint) }

    func pick(_ i: Int) {
        paint = i
        touchedAt = Date.timeIntervalSinceReferenceDate
        sounds.drop(i)
    }

    func turnPage() {
        picture = shelf.next(after: picture)
        washes = shelf.paints(for: picture).map { Wash(paint: $0) }
        isFinished = shelf.isFinished(picture)
        aliveAt = .infinity
        touchedAt = Date.timeIntervalSinceReferenceDate
        splashes = []
        fingers = [:]
    }

    // MARK: Touch

    private func scale(_ size: CGSize) -> Double { max(min(size.width, size.height), 1) / 100 }

    func touch(_ id: ObjectIdentifier, _ phase: UITouch.Phase, _ point: CGPoint, in size: CGSize) {
        let s = scale(size)
        let p = CGPoint(x: (point.x - size.width / 2) / s, y: (point.y - size.height / 2) / s)
        switch phase {
        case .began:
            let i = picture.cell(at: p, forgiving: true) ?? picture.cells.count
            fingers[id] = i
            fill(i, from: p)
        case .moved:
            // A finger sliding into the next area colors it too.
            guard let last = fingers[id] else { return }
            let i = picture.cell(at: p, forgiving: false) ?? picture.cells.count
            guard i != last else { return }
            fingers[id] = i
            if i < picture.cells.count, washes[i].paint != paint { fill(i, from: p) }
        default:
            fingers[id] = nil
        }
    }

    /// Colors area `i` with the paint in hand, spreading from `p`.
    func fill(_ i: Int, from p: CGPoint) {
        let now = Date.timeIntervalSinceReferenceDate
        touchedAt = now
        sounds.drop(paint)
        if isFinished { hopAt = now }
        guard washes[i].paint != paint else { return }
        washes[i] = Wash(paint: paint, before: washes[i].paint, from: p, at: now)
        splashes = splashes.filter { now - $0.at < 2 } + [Splash(at: now, from: p, paint: paint, count: 6, speed: 26)]
        shelf.save(paints, for: picture)
        guard !isFinished, shelf.isFinished(picture) else { return }
        // Let the last wash dry, then the picture wakes up.
        isFinished = true
        aliveAt = now + 0.7
        for k in 0..<6 {
            splashes.append(Splash(at: aliveAt, from: CGPoint(x: 0, y: -10), paint: k, count: 7, speed: 62 + Double(k) * 7))
        }
        sounds.cheer(after: 0.7)
        AccessibilityNotification.Announcement(String(localized: "다 칠했어요")).post()
    }

    // MARK: Drawing

    func draw(_ ctx: GraphicsContext, size: CGSize, now: Double, calm: Bool) {
        let s = scale(size), n = picture.cells.count
        let half = CGSize(width: size.width / s / 2, height: size.height / s / 2)
        var page = ctx
        page.translateBy(x: size.width / 2, y: size.height / 2)
        page.scaleBy(x: s, y: s)
        let sheet = Path(CGRect(x: -half.width, y: -half.height, width: half.width * 2, height: half.height * 2))
        page.fill(sheet, with: .color(.white))
        // The paper takes only a tint, so the picture still stands out.
        var tint = page
        tint.opacity = 0.4
        paintWash(washes[n], on: sheet, in: tint, now: now, calm: calm)

        let alive = calm ? 0 : min(max((now - aliveAt) * 3, 0), 1)
        let hop = calm ? 0 : Self.jelly(now - hopAt, 0.5)
        page.scaleBy(x: 0.96 + hop * 0.08, y: 0.96 + hop * 0.08)
        // Nobody touched the page for a while: an empty area glows, one after another.
        let empty = (0..<n).filter { washes[$0].paint == nil }
        let idle = now - touchedAt - 4
        let glowing = idle > 0 && !empty.isEmpty ? empty[Int(idle / 1.1) % empty.count] : nil

        ColoringArt.draw(picture, in: page, time: now, alive: alive, spin: (now - aliveAt) * 5.5) { cell, i in
            var c = cell
            let bump = calm ? 0 : Self.jelly(now - self.washes[i].at, 0.45) * 0.07
            let path = self.picture.cells[i].path, b = path.boundingRect
            c.translateBy(x: b.midX, y: b.midY)
            c.scaleBy(x: 1 + bump, y: 1 + bump)
            c.translateBy(x: -b.midX, y: -b.midY)
            self.paintWash(self.washes[i], on: path, in: c, now: now, calm: calm)
            if i == glowing {
                let beat = sin((idle / 1.1).truncatingRemainder(dividingBy: 1) * .pi)
                c.fill(path, with: .color(ColoringPaint.color(self.paint).opacity(0.34 * beat)))
            }
        }
        if !calm { drawSplashes(page, now: now) }
    }

    /// Settled paint, or the new paint growing over the old from where the finger was.
    private func paintWash(_ w: Wash, on path: Path, in ctx: GraphicsContext, now: Double, calm: Bool) {
        let u = (now - w.at) / Self.spread
        guard u < 1, !calm else {
            ctx.fill(path, with: .color(ColoringPaint.color(w.paint)))
            return
        }
        ctx.fill(path, with: .color(ColoringPaint.color(w.before)))
        let b = path.boundingRect
        let far = hypot(max(w.from.x - b.minX, b.maxX - w.from.x), max(w.from.y - b.minY, b.maxY - w.from.y))
        let r = far * 1.25 * (1 - pow(1 - max(u, 0), 3))
        var c = ctx
        c.clip(to: path)
        c.fill(Self.blob(w.from, r * 1.1, seed: w.from.x + 1), with: .color(ColoringPaint.color(w.paint).opacity(0.4)))
        c.fill(Self.blob(w.from, r, seed: w.from.x), with: .color(ColoringPaint.color(w.paint)))
    }

    /// A drop of paint: a circle with a wobbly edge.
    private static func blob(_ o: CGPoint, _ r: Double, seed: Double) -> Path {
        var p = Path()
        p.addLines((0..<28).map { k in
            let a = Double(k) / 28 * 2 * .pi
            let q = r * (1 + 0.1 * sin(a * 3 + seed) + 0.06 * sin(a * 7 - seed * 2))
            return CGPoint(x: o.x + cos(a) * q, y: o.y + sin(a) * q)
        })
        p.closeSubpath()
        return p
    }

    private func drawSplashes(_ ctx: GraphicsContext, now: Double) {
        for splash in splashes {
            let t = now - splash.at, life = splash.count > 6 ? 1.6 : 0.6
            guard t > 0, t < life else { continue }
            for k in 0..<splash.count {
                let a = Double(k) / Double(splash.count) * 2 * .pi + Double(splash.paint) * 0.7
                let x = splash.from.x + cos(a) * splash.speed * t
                let y = splash.from.y + (sin(a) * splash.speed - 20) * t + 45 * t * t
                let r = (splash.count > 6 ? 1.9 : 1.3) * (1 - t / life)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(ColoringPaint.color(splash.paint)))
            }
        }
    }

    /// A wobble that dies out within `span` seconds.
    private static func jelly(_ t: Double, _ span: Double) -> Double {
        t >= 0 && t < span ? sin(t * 19) * (1 - t / span) : 0
    }
}

/// Draws a picture's areas and ink lines; the caller colors each area.
enum ColoringArt {
    static func draw(_ picture: ColoringPicture, in ctx: GraphicsContext, time: Double = 0, alive: Double = 0,
                     spin: Double = 0, color: (GraphicsContext, Int) -> Void) {
        var hero = ctx
        if alive > 0 { dance(picture.id, &hero, time, alive) }
        for (i, cell) in picture.cells.enumerated() {
            var c = cell.still ? ctx : hero
            if alive > 0 { move(cell, &c, time + Double(i), alive, spin) }
            color(c, i)
            c.stroke(cell.path, with: .color(ColoringPaint.ink),
                     style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            if let white = cell.white {
                c.fill(white, with: .color(.white))
                c.stroke(white, with: .color(ColoringPaint.ink), lineWidth: 1.2)
            }
            if let ink = cell.ink { c.fill(ink, with: .color(ColoringPaint.ink)) }
            if let line = cell.line {
                c.stroke(line, with: .color(ColoringPaint.ink),
                         style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// The whole picture: the fish swims, the house hops, the boat rocks.
    private static func dance(_ id: String, _ c: inout GraphicsContext, _ t: Double, _ a: Double) {
        let (dx, dy, turn, foot): (Double, Double, Double, Double) = switch id {
        case "fish":      (sin(t * 1.7) * 3, sin(t * 3.4) * 2, sin(t * 3.4) * 0.06, 0)
        case "house":     (0, -abs(sin(t * 4.5)) * 5, sin(t * 4.5) * 0.03, 34)
        case "butterfly": (sin(t * 1.5) * 5, sin(t * 3) * 4, sin(t * 1.5) * 0.12, 0)
        case "car":       (sin(t * 1.5) * 3, -abs(sin(t * 11)) * 0.9, sin(t * 3) * 0.015, 28)
        case "flower":    (0, 0, sin(t * 2.2) * 0.09, 42)
        default:          (sin(t * 1.1) * 2.5, sin(t * 2.2 + 1) * 1.5, sin(t * 2.2) * 0.08, 30)
        }
        c.translateBy(x: dx * a, y: dy * a + foot)
        c.rotate(by: .radians(turn * a))
        c.translateBy(x: 0, y: -foot)
    }

    private static func move(_ cell: ColoringPicture.Cell, _ c: inout GraphicsContext, _ t: Double, _ a: Double,
                             _ spin: Double) {
        c.translateBy(x: cell.pivot.x, y: cell.pivot.y)
        switch cell.motion {
        case .none:  break
        case .wag:   c.rotate(by: .radians(sin(t * 9) * 0.26 * a))
        // Both wings beat together, so the phase of each area is left out.
        case .flap:  c.scaleBy(x: 1 - a * 0.32 * (0.5 + 0.5 * sin(spin * 2)), y: 1)
        case .spin:  c.rotate(by: .radians(spin))
        case .float: c.translateBy(x: 0, y: sin(t * 4) * 3 * a)
        case .beat:  c.scaleBy(x: 1 + sin(t * 5) * 0.1 * a, y: 1 + sin(t * 5) * 0.1 * a)
        case .sway:  c.rotate(by: .radians(sin(spin * 0.55) * 0.5 * a))
        }
        c.translateBy(x: -cell.pivot.x, y: -cell.pivot.y)
    }
}

// MARK: - Home card

/// A coloring picture the way the kid left it: a white page, or their colors.
struct ColoringThumb: View {
    let picture: ColoringPicture
    let paints: [Int?]

    var body: some View {
        Canvas { ctx, size in
            var page = ctx
            page.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            page.fill(Path(CGRect(origin: .zero, size: size)),
                      with: .color(ColoringPaint.color(paints.last ?? nil).opacity(0.4)))
            let s = min(size.width, size.height) / 104
            page.translateBy(x: size.width / 2, y: size.height / 2)
            page.scaleBy(x: s, y: s)
            ColoringArt.draw(picture, in: page) { c, i in
                c.fill(picture.cells[i].path, with: .color(ColoringPaint.color(paints[i])))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The card on both home screens. A palette in the corner says "color me".
struct ColoringCard: View {
    let picture: ColoringPicture
    let locked: Bool
    let action: () -> Void
    @ObservedObject private var shelf = ColoringShelf.shared

    var body: some View {
        Button(action: action) {
            ColoringThumb(picture: picture, paints: shelf.paints(for: picture))
                .opacity(locked ? 0.5 : 1)
                .background(.white)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: locked ? "lock.fill" : "paintpalette.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Stage.stageInk)
                        .padding(8)
                        .background(Circle().fill(Stage.stage))
                        .padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.gray.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("색칠 놀이 \(picture.number)"))
        .accessibilityValue(locked ? Text("잠김") : Text(verbatim: ""))
    }
}

// MARK: - Touch

/// Every finger counts: a small child leans a palm on the page while tapping.
private struct TapPad: UIViewRepresentable {
    let label: LocalizedStringResource
    let onTouch: (ObjectIdentifier, UITouch.Phase, CGPoint, CGSize) -> Void

    func makeUIView(context: Context) -> Pad {
        let pad = Pad()
        pad.isMultipleTouchEnabled = true
        pad.isAccessibilityElement = true
        pad.accessibilityLabel = String(localized: label)
        pad.accessibilityTraits = .allowsDirectInteraction
        pad.accessibilityIdentifier = "coloringPage"
        return pad
    }

    func updateUIView(_ pad: Pad, context: Context) { pad.onTouch = onTouch }

    final class Pad: UIView {
        var onTouch: ((ObjectIdentifier, UITouch.Phase, CGPoint, CGSize) -> Void)?

        private func send(_ touches: Set<UITouch>, _ phase: UITouch.Phase) {
            for t in touches { onTouch?(ObjectIdentifier(t), phase, t.location(in: self), bounds.size) }
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, .began) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, .moved) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, .ended) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, .cancelled) }
    }
}

// MARK: - Sound

/// A soft "plink" for each paint, and a little rising tune when the picture
/// wakes up. Quiet when the iPad is muted.
@MainActor
final class ColoringSounds {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var turn = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var before: AVAudioSession.Category?
    /// One pentatonic note per paint, so any order sounds nice.
    private static let notes = [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]
    private lazy var plinks = Self.notes.map { tone($0) }

    func start() {
        let session = AVAudioSession.sharedInstance()
        before = session.category
        try? session.setCategory(.ambient)
        if players.isEmpty {
            players = (0..<6).map { _ in AVAudioPlayerNode() }
            for p in players {
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
            }
        }
        try? engine.start()
    }

    func stop() {
        players.forEach { $0.stop() }
        engine.stop()
        if let before { try? AVAudioSession.sharedInstance().setCategory(before) }
    }

    func drop(_ paint: Int) { play(paint) }

    func cheer(after delay: Double) {
        for (k, note) in [0, 2, 3, 5].enumerated() {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay + Double(k) * 0.13))
                self?.play(note)
            }
        }
    }

    private func play(_ note: Int) {
        // A call or another app may have stopped the engine: pick up again.
        guard !players.isEmpty, engine.isRunning || (try? engine.start()) != nil, let plink = plinks[note] else { return }
        let player = players[turn % players.count]
        turn += 1
        player.scheduleBuffer(plink, at: nil, options: .interrupts)
        player.play()
    }

    /// A short, round, water-drop note.
    private func tone(_ hz: Double) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate, count = Int(rate * 0.5)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        for i in 0..<count {
            let t = Double(i) / rate
            let body = sin(2 * .pi * hz * t) + 0.25 * sin(4 * .pi * hz * t) * exp(-t * 18)
            out[i] = Float(body * exp(-t * 9) * min(t / 0.004, 1) * 0.28)
        }
        return buffer
    }
}
