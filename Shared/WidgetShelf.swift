import Foundation

/// The drawing hung on the Home Screen: its pages as small PNGs, in a folder
/// both the app and the widget can read. The app writes, the widget shows.
enum WidgetShelf {
    static let group = "group.com.leeo.RotoscopeiPad"
    /// Enough pages to see it move, few enough for a widget's memory.
    static let maxPages = 12
    static let pageSide: CGFloat = 400

    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("Hung", isDirectory: true)
    }

    /// The hung pages, first page first.
    static func pages(in folder: URL? = folder) -> [URL] {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "png" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Takes the old drawing down and hangs this one. False when there is nowhere to hang it.
    @discardableResult
    static func hang(_ pages: [Data], in folder: URL? = folder) -> Bool {
        guard let folder, !pages.isEmpty else { return false }
        let files = FileManager.default
        // Built beside the old one, then swapped in, so the widget never reads half a drawing.
        let fresh = folder.deletingLastPathComponent().appendingPathComponent("Hung-new", isDirectory: true)
        try? files.removeItem(at: fresh)
        do {
            try files.createDirectory(at: fresh, withIntermediateDirectories: true)
            for (i, page) in pages.enumerated() {
                try page.write(to: fresh.appendingPathComponent(String(format: "%02d.png", i)))
            }
            try? files.removeItem(at: folder)
            try files.moveItem(at: fresh, to: folder)
            return true
        } catch { return false }
    }

    /// Which of `count` pages to hang: all of them, or `maxPages` spread evenly from first to last.
    static func sample(_ count: Int) -> [Int] {
        guard count > maxPages else { return Array(0..<max(count, 0)) }
        return (0..<maxPages).map { $0 * (count - 1) / (maxPages - 1) }
    }
}
