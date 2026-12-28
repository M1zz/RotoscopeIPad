import SwiftUI

/// 색칠 놀이의 그림 한 장: 아직 선을 못 긋는 아이가 칸을 톡 눌러 채운다.
/// 그림과 규칙은 조물조물의 색칠 놀이에서 왔다.
struct ColoringPicture: Identifiable {
    /// How a cell moves once the whole picture is colored and comes alive.
    enum Motion { case none, wag, flap, spin, float, beat, sway }

    /// One area to fill, in picture coordinates: center 0, 100 wide.
    struct Cell {
        var path: Path
        var motion: Motion = .none
        var pivot = CGPoint.zero
        /// Eyes, spokes, a smile: drawn on top, never colored.
        var white: Path?
        var ink: Path?
        var line: Path?
        /// Ground, sea, sun: stays put while the hero dances.
        var still = false
    }

    /// Saved with the kid's colors — never rename.
    let id: String
    let cells: [Cell]

    static let all: [ColoringPicture] = [
        .init(id: "fish", cells: fish), .init(id: "house", cells: house),
        .init(id: "butterfly", cells: butterfly), .init(id: "car", cells: car),
        .init(id: "flower", cells: flower), .init(id: "boat", cells: boat)
    ]

    /// 1-based place on the home screen, for VoiceOver.
    var number: Int { (Self.all.firstIndex { $0.id == id } ?? 0) + 1 }

    /// The topmost cell under a point. A finger on a line or just outside
    /// still counts for the cell next to it.
    func cell(at p: CGPoint, forgiving: Bool) -> Int? {
        func hit(_ q: CGPoint) -> Int? { cells.indices.last { cells[$0].path.contains(q) } }
        if let i = hit(p) { return i }
        guard forgiving else { return nil }
        for k in 0..<8 {
            let a = Double(k) / 8 * 2 * .pi
            if let i = hit(CGPoint(x: p.x + cos(a) * 4, y: p.y + sin(a) * 4)) { return i }
        }
        return nil
    }
}

/// Six paints, big enough for the smallest hands.
enum ColoringPaint {
    static let hexes = ["E8604A", "F5C93A", "4FB8A0", "4FA3DC", "9A7FD0", "EE8FA8"]
    static let ink = Color(rgbHex: "3A3550")

    static func color(_ i: Int?) -> Color { i.map { Color(rgbHex: hexes[$0]) } ?? .white }

    static func name(_ i: Int) -> Text {
        [Text("빨강"), Text("노랑"), Text("초록"), Text("파랑"), Text("보라"), Text("분홍")][i]
    }
}

/// What the kid colored so far, kept on this device: one list of paints per
/// picture (nil = still white; the last entry is the paper itself).
@MainActor
final class ColoringShelf: ObservableObject {
    static let shared = ColoringShelf()
    private static let key = "coloringPages"

    @Published private(set) var pages: [String: [Int?]]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pages = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: [Int?]].self, from: $0) } ?? [:]
    }

    /// The saved paints, or a blank page if there are none that fit this picture.
    func paints(for picture: ColoringPicture) -> [Int?] {
        let blank = [Int?](repeating: nil, count: picture.cells.count + 1)
        guard let saved = pages[picture.id], saved.count == blank.count,
              saved.allSatisfy({ $0.map(ColoringPaint.hexes.indices.contains) ?? true }) else { return blank }
        return saved
    }

    func isFinished(_ picture: ColoringPicture) -> Bool {
        paints(for: picture).dropLast().allSatisfy { $0 != nil }
    }

    func save(_ paints: [Int?], for picture: ColoringPicture) {
        pages[picture.id] = paints
        if let data = try? JSONEncoder().encode(pages) { defaults.set(data, forKey: Self.key) }
    }

    /// After a finished picture: the next one still waiting for colors.
    /// When all six are done the next page starts over, clean.
    func next(after picture: ColoringPicture) -> ColoringPicture {
        let all = ColoringPicture.all
        let later = (1...all.count).map { all[(picture.number - 1 + $0) % all.count] }
        if let waiting = later.first(where: { !isFinished($0) }) { return waiting }
        save([Int?](repeating: nil, count: later[0].cells.count + 1), for: later[0])
        return later[0]
    }
}

// MARK: - The six pictures

extension ColoringPicture {
    private static func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ turn: Double = 0) -> Path {
        Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
            .applying(CGAffineTransform(translationX: x, y: y).rotated(by: turn))
    }
    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }
    private static func poly(_ pts: [(Double, Double)]) -> Path {
        var p = Path()
        p.addLines(pts.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
    }
    private static func lines(_ segments: [[(Double, Double)]]) -> Path {
        var p = Path()
        for s in segments { p.addLines(s.map { CGPoint(x: $0.0, y: $0.1) }) }
        return p
    }
    private static func smile(_ x: Double, _ y: Double, _ w: Double, _ dip: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x - w, y: y))
        p.addQuadCurve(to: CGPoint(x: x + w, y: y), control: CGPoint(x: x, y: y + dip))
        return p
    }
    /// Two eyes and a smile.
    private static func face(_ x: Double, _ y: Double, _ k: Double) -> (eyes: Path, smile: Path) {
        var eyes = oval(x - k, y - k * 0.3, k * 0.42, k * 0.42)
        eyes.addPath(oval(x + k, y - k * 0.3, k * 0.42, k * 0.42))
        return (eyes, smile(x, y + k * 0.5, k * 0.8, k * 0.8))
    }
    /// The part of the fish's body between two upright cuts.
    private static func slice(_ x0: Double, _ x1: Double) -> Path {
        let (cx, rx, ry) = (4.0, 28.0, 19.0)
        let t0 = acos(min(max((x0 - cx) / rx, -1), 1)), t1 = acos(min(max((x1 - cx) / rx, -1), 1))
        let angles = (0...16).map { t0 + (t1 - t0) * Double($0) / 16 }
        return poly(angles.map { (cx + rx * cos($0), -ry * sin($0)) }
                    + angles.reversed().map { (cx + rx * cos($0), ry * sin($0)) })
    }

    private static var fish: [Cell] {
        [Cell(path: poly([(-20, 0), (-45, -19), (-41, 0), (-45, 19)]), motion: .wag, pivot: CGPoint(x: -22, y: 0)),
         Cell(path: poly([(-12, -14), (0, -38), (18, -14)])),
         Cell(path: poly([(-10, 14), (3, 37), (16, 14)])),
         Cell(path: slice(-24, -7)), Cell(path: slice(-7, 12)),
         Cell(path: slice(12, 32), white: oval(22, -5, 4.4, 4.4), ink: oval(23, -5, 2.2, 2.2), line: smile(26, 5, 4, 3)),
         Cell(path: oval(39, -21, 7, 7), motion: .float, still: true),
         Cell(path: oval(28, -37, 7, 7), motion: .float, still: true)]
    }

    private static var house: [Cell] {
        [Cell(path: box(-46, 29, 92, 17, 6), still: true),
         Cell(path: box(13, -43, 15, 28, 2)),
         Cell(path: box(-27, -10, 54, 43, 2)),
         Cell(path: poly([(-37, -8), (0, -41), (37, -8)])),
         Cell(path: box(6, 6, 16, 27, 8), ink: oval(18.5, 22, 1.4, 1.4)),
         Cell(path: box(-22, -1, 19, 19, 3), line: lines([[(-12.5, -1), (-12.5, 18)], [(-22, 8.5), (-3, 8.5)]])),
         Cell(path: oval(0, -21, 7, 7), motion: .beat, pivot: CGPoint(x: 0, y: -21))]
    }

    private static var butterfly: [Cell] {
        var cells: [Cell] = []
        for s in [-1.0, 1.0] { cells.append(Cell(path: oval(s * 18, 17, 15, 14, s * 0.3), motion: .flap)) }
        for s in [-1.0, 1.0] { cells.append(Cell(path: oval(s * 22, -13, 22, 19.5, s * 0.4), motion: .flap)) }
        for s in [-1.0, 1.0] { cells.append(Cell(path: oval(s * 25, -13, 7, 7), motion: .flap)) }
        cells.append(Cell(path: box(-7, -20, 14, 45, 7)))
        let f = face(0, -25, 2.8)
        var feelers = f.smile
        for s in [-1.0, 1.0] {
            feelers.move(to: CGPoint(x: s * 3, y: -32))
            feelers.addQuadCurve(to: CGPoint(x: s * 11, y: -43), control: CGPoint(x: s * 4, y: -41))
        }
        cells.append(Cell(path: oval(0, -25, 8, 8), ink: f.eyes, line: feelers))
        return cells
    }

    private static var car: [Cell] {
        // The window frames are too thin to tap, so they belong to the body.
        let shell = poly([(-30, -6), (-22, -33), (19, -33), (32, -6)]).union(box(-43, -6, 86, 25, 10))
        let wheels = [-23.0, 23.0].map { x in
            Cell(path: oval(x, 19, 11, 11), motion: .spin, pivot: CGPoint(x: x, y: 19), white: oval(x, 19, 4.4, 4.4),
                 line: lines([[(x - 4.4, 19), (x + 4.4, 19)], [(x, 14.6), (x, 23.4)]]))
        }
        return [Cell(path: box(-46, 27, 92, 18, 6), still: true),
                Cell(path: shell, white: oval(37.5, 3, 3, 4), line: lines([[(-12, 1), (-6, 1)]])),
                Cell(path: poly([(-24, -9), (-18.5, -29), (-2, -29), (-2, -9)])),
                Cell(path: poly([(2, -9), (2, -29), (16, -29), (26, -9)]))] + wheels
    }

    private static var flower: [Cell] {
        let heart = CGPoint(x: 0, y: -14)
        var cells = [Cell(path: box(-7, -6, 14, 51, 7))]
        for s in [-1.0, 1.0] { cells.append(Cell(path: oval(s * 22, 25, 15, 8.5, -s * 0.5))) }
        for k in 0..<6 {
            let a = Double(k) / 6 * 2 * .pi - .pi / 2
            cells.append(Cell(path: oval(cos(a) * 17, -14 + sin(a) * 17, 11.5, 11.5), motion: .sway, pivot: heart))
        }
        let f = face(0, -14, 3.2)
        cells.append(Cell(path: oval(0, -14, 10.5, 10.5), ink: f.eyes, line: f.smile))
        return cells
    }

    private static var boat: [Cell] {
        var sea = Path()
        sea.move(to: CGPoint(x: -46, y: 32.5))
        for k in 0..<4 {
            let x = -46 + Double(k) * 23
            sea.addQuadCurve(to: CGPoint(x: x + 23, y: 32.5), control: CGPoint(x: x + 11.5, y: 27.5))
        }
        sea.addLine(to: CGPoint(x: 46, y: 46))
        sea.addLine(to: CGPoint(x: -46, y: 46))
        sea.closeSubpath()
        return [Cell(path: oval(-33, -31, 10.5, 10.5), motion: .beat, pivot: CGPoint(x: -33, y: -31), still: true),
                Cell(path: poly([(-4, -30), (-4, -2), (-30, -2)])),
                Cell(path: poly([(4, -43), (4, -2), (36, -2)])),
                Cell(path: poly([(-39, 2), (39, 2), (28, 38), (-28, 38)]), line: lines([[(0, -45), (0, 2)]])),
                Cell(path: poly([(-39, 2), (39, 2), (34.7, 16), (-34.7, 16)])),
                Cell(path: sea, still: true)]
    }
}
