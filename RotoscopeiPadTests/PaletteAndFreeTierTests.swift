import XCTest
import SwiftUI
import LeeoKit
@testable import RotoscopeiPad

/// Colors, brush sizes and the free-tier rules — what a parent sees on the
/// screen and on the bill.
@MainActor
final class PaletteAndFreeTierTests: XCTestCase {

    // MARK: - Hex colors

    func testHexParsesIntoRGBComponents() {
        let c = "FF9500".rgbComponents
        XCTAssertEqual(c.r, 1, accuracy: 1e-6)
        XCTAssertEqual(c.g, CGFloat(0x95) / 255, accuracy: 1e-6)
        XCTAssertEqual(c.b, 0, accuracy: 1e-6)

        let hash = "#007AFF".rgbComponents
        XCTAssertEqual(hash.r, 0, accuracy: 1e-6)
        XCTAssertEqual(hash.g, CGFloat(0x7A) / 255, accuracy: 1e-6)
        XCTAssertEqual(hash.b, 1, accuracy: 1e-6)
    }

    func testEveryPaletteColorRoundTripsThroughColor() {
        for hex in RotoProject.palette {
            XCTAssertEqual(Color(rgbHex: hex).hexString, hex)
        }
    }

    func testPaletteHasNoDuplicates() {
        XCTAssertEqual(Set(RotoProject.palette).count, RotoProject.palette.count)
    }

    /// The VoiceOver names read the sizes by position (thin → thick, small → big).
    func testSizePresetsAreOrderedSmallestFirst() {
        let widths = RotoProject.widthPresets.map(\.value)
        XCTAssertEqual(widths, widths.sorted())
        XCTAssertEqual(Set(widths).count, widths.count)
        XCTAssertEqual(RotoProject.stampSizePresets, RotoProject.stampSizePresets.sorted())
    }

    // MARK: - Free tier

    private var freeGate: LeeoGate {
        LeeoGate(policy: RotoscopeiPadSpec.gate, hasPro: false, isTrialActive: false)
    }

    func testFreeInstallKeepsThreeWorks() {
        XCTAssertTrue(freeGate.evaluate(FreeTier.projectKey, current: 2).isAllowed)
        XCTAssertFalse(freeGate.evaluate(FreeTier.projectKey, current: 3).isAllowed)
    }

    func testOnlyOneFreeVideoImport() {
        XCTAssertTrue(freeGate.evaluate(FreeTier.videoImportKey, current: 0).isAllowed)
        XCTAssertFalse(freeGate.evaluate(FreeTier.videoImportKey, current: 1).isAllowed)
    }

    func testPremiumGuideSetsNeedThePass() {
        XCTAssertFalse(freeGate.allows(FreeTier.premiumPresetKey))
        let paid = LeeoGate(policy: RotoscopeiPadSpec.gate, hasPro: true, isTrialActive: false)
        XCTAssertTrue(paid.allows(FreeTier.premiumPresetKey))
        XCTAssertTrue(paid.evaluate(FreeTier.projectKey, current: 500).isAllowed)
    }

    func testOpeningARoomToDrawTogetherNeedsThePass() {
        XCTAssertFalse(freeGate.allows(FreeTier.togetherKey))
        let paid = LeeoGate(policy: RotoscopeiPadSpec.gate, hasPro: true, isTrialActive: false)
        XCTAssertTrue(paid.allows(FreeTier.togetherKey))
    }

    func testRecordingLimitOnlyForFreeInstalls() {
        XCTAssertEqual(FreeTier.recordingLimit(hasPro: false), 15)
        XCTAssertNil(FreeTier.recordingLimit(hasPro: true))
    }

    func testFreeGuideSetsAreBundled() {
        let bundled = Set(PresetLibrary.all.map(\.id))
        XCTAssertFalse(bundled.isEmpty)
        XCTAssertTrue(FreeTier.freePresetIDs.isSubset(of: bundled),
                      "a free guide set is missing from Presets/")
        for preset in PresetLibrary.all {
            XCTAssertEqual(FreeTier.isFree(preset), FreeTier.freePresetIDs.contains(preset.id))
            XCTAssertFalse(preset.frameURLs.isEmpty, "\(preset.id) has no pages")
        }
    }

    func testEveryLockReasonHasAPictureAndAMessage() {
        for reason in [LockReason.projects, .presets, .video, .recording, .coloring, .general] {
            XCTAssertFalse(reason.icon.isEmpty)
            XCTAssertFalse(reason.message.isEmpty)
        }
    }
}

/// Siri "팔랑북에서 토끼 따라 그리기" 의 이름 목록 — 모든 이름이 들어 있는 세트를 가리키고, 세트를 빠뜨리지 않는다.
@MainActor
final class TraceSetShortcutTests: XCTestCase {
    func testEveryNameMatchesABundledSet() {
        let bundled = Set(PresetLibrary.all.map(\.id))
        XCTAssertEqual(Set(TraceSet.allCases.map(\.presetID)), bundled)
    }
}

/// 예전 그림으로 시작한 작품은 그 그림 위에서 계속 열린다.
@MainActor
final class RetiredPresetTests: XCTestCase {
    func testWorksOnTheFirstEditionKeepTheirGuides() throws {
        for set in TraceSet.allCases {
            let old = try XCTUnwrap(PresetLibrary.preset(id: set.rawValue), set.rawValue)
            let new = try XCTUnwrap(PresetLibrary.preset(id: set.presetID), set.presetID)
            XCTAssertEqual(old.frameURLs.count, 20)
            XCTAssertEqual(new.frameURLs.count, 20)
            XCTAssertEqual(old.pageOpacity, 1)
            XCTAssertLessThan(new.pageOpacity, 1)
            XCTAssertFalse(PresetLibrary.all.contains { $0.id == set.rawValue })
        }
    }
}

/// 색칠 놀이
@MainActor
final class ColoringTests: XCTestCase {
    private func shelf(_ name: String = #function) -> ColoringShelf {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return ColoringShelf(defaults: defaults)
    }

    func testColoringIsInThePass() {
        XCTAssertFalse(LeeoGate(policy: RotoscopeiPadSpec.gate, hasPro: false, isTrialActive: false).allows(FreeTier.coloringKey))
    }

    /// Every area can be reached with a finger: none is buried under another.
    func testEveryAreaCanBeTapped() {
        XCTAssertEqual(ColoringPicture.all.count, 6)
        for picture in ColoringPicture.all {
            var reached = Set<Int>()
            for x in stride(from: -50.0, to: 50, by: 1) {
                for y in stride(from: -50.0, to: 50, by: 1) {
                    if let i = picture.cell(at: CGPoint(x: x, y: y), forgiving: false) { reached.insert(i) }
                }
            }
            XCTAssertEqual(reached, Set(picture.cells.indices), picture.id)
        }
    }

    func testFillingEveryAreaWakesThePictureAndIsKept() {
        let shelf = shelf(), picture = ColoringPicture.all[0]
        let table = ColoringTable(picture: picture, shelf: shelf)
        table.pick(3)
        for i in picture.cells.indices {
            XCTAssertFalse(table.isFinished)
            table.fill(i, from: .zero)
        }
        XCTAssertTrue(table.isFinished)
        XCTAssertTrue(shelf.isFinished(picture))
        XCTAssertEqual(ColoringTable(picture: picture, shelf: shelf).paints.dropLast(), picture.cells.map { _ in 3 }[...])
    }

    func testNextSkipsFinishedPicturesAndStartsOverWhenAllAreDone() {
        let shelf = shelf(), all = ColoringPicture.all
        func finish(_ p: ColoringPicture) { shelf.save([Int?](repeating: 1, count: p.cells.count + 1), for: p) }
        finish(all[0]); finish(all[1])
        XCTAssertEqual(shelf.next(after: all[0]).id, all[2].id)
        all.forEach(finish)
        XCTAssertEqual(shelf.next(after: all[5]).id, all[0].id)
        XCTAssertFalse(shelf.isFinished(all[0]))
        XCTAssertTrue(shelf.isFinished(all[1]))
    }
}
