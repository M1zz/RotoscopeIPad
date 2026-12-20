import SwiftUI
import WidgetKit

/// Hangs the kid's latest drawing on the Home Screen. A flipbook turns one
/// page a minute, as fast as a widget may; a tap opens the app.
@main
struct PalangWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HungDrawing", provider: HungProvider()) { entry in
            HungView(page: entry.page)
                .containerBackground(.white, for: .widget)
        }
        .configurationDisplayName("내 그림 걸기")
        .description("마지막에 그린 그림을 홈 화면에 걸어요. 여러 장이면 한 장씩 넘어가요.")
        .supportedFamilies([.systemSmall, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct HungEntry: TimelineEntry {
    let date: Date
    let page: URL?
}

struct HungProvider: TimelineProvider {
    func placeholder(in context: Context) -> HungEntry { HungEntry(date: .now, page: nil) }

    func getSnapshot(in context: Context, completion: @escaping (HungEntry) -> Void) {
        completion(HungEntry(date: .now, page: WidgetShelf.pages().first))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HungEntry>) -> Void) {
        let pages = WidgetShelf.pages()
        // One picture, or none yet: nothing to turn until the app hangs another.
        guard pages.count > 1 else {
            return completion(Timeline(entries: [HungEntry(date: .now, page: pages.first)], policy: .never))
        }
        let now = Date.now
        let entries = (0..<60).map {
            HungEntry(date: now.addingTimeInterval(Double($0) * 60), page: pages[$0 % pages.count])
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct HungView: View {
    let page: URL?

    var body: some View {
        if let page, let image = UIImage(contentsOfFile: page.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text("내 작품"))
        } else {
            VStack(spacing: 10) {
                Image(systemName: "paintbrush.pointed.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.orange)
                Text("그림을 그리면 여기에 걸려요")
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color(white: 0.35))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
            }
            .padding()
        }
    }
}
