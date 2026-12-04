import SwiftUI
import TipKit

/// The pages of the flipbook, lined up as small pictures on the night stage.
/// The page being drawn wears the sky ring; a tap goes to that page, the
/// pencil at the end moves on to draw the next one.
struct PageStrip: View {
    @EnvironmentObject var project: RotoProject
    let compact: Bool
    let nextTip: NextPageTip
    let onNext: () -> Void
    let onHide: () -> Void

    private var pageHeight: CGFloat { compact ? 40 : 54 }
    private var buttonHeight: CGFloat { compact ? 44 : 52 }
    /// Pages keep the shape of the paper, within reason for very wide or tall ones.
    private var pageWidth: CGFloat {
        let size = project.canvasSize
        return min(max(pageHeight * size.width / max(size.height, 1), pageHeight * 0.6), pageHeight * 1.8)
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            pages
            nextButton
            hideButton
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.vertical, compact ? 6 : 10)
        .background(Stage.stage.ignoresSafeArea(edges: .bottom))
        // Pages are frames on a time axis, like a video scrubber: earlier on
        // the left, later on the right, in every language (Arabic too).
        .environment(\.layoutDirection, .leftToRight)
    }

    private var pages: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) {
                    ForEach(0..<project.frameCount, id: \.self) { i in
                        pageButton(i)
                    }
                }
            }
            .onChange(of: project.currentFrame, initial: true) { _, page in
                withAnimation(project.isPlaying ? nil : .easeOut(duration: 0.2)) {
                    proxy.scrollTo(page, anchor: .center)
                }
            }
        }
        .frame(height: pageHeight + 12)
        .background(alignment: .leading) { previousAction }
        // VoiceOver: one control that flips pages, as the slider was.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("장 넘기기"))
        .accessibilityValue(Text(verbatim: "\(project.currentFrame + 1) / \(project.frameCount)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: project.step(by: 1)
            case .decrement: project.step(by: -1)
            @unknown default: break
            }
        }
    }

    /// "이전 그림" has no button any more (a tap on a page does it), but
    /// saying "이전" to Voice Control still turns back one page: this is the
    /// spoken name's target, with nothing to see and nothing to touch.
    @ViewBuilder
    private var previousAction: some View {
        if project.currentFrame > 0 {
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityElement()
                .accessibilityLabel(Text("이전 그림"))
                .accessibilityInputLabels([Text("이전"), Text("이전 그림")])
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { project.step(by: -1) }
        }
    }

    private func pageButton(_ i: Int) -> some View {
        let current = i == project.currentFrame
        return Button { project.goToFrame(i) } label: {
            PageThumb(mask: project.masks[i])
                .equatable()
                .frame(width: pageWidth, height: pageHeight)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .opacity(current ? 1 : 0.8)
                .padding(6)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Stage.sky, lineWidth: current ? 4 : 0)
                        .padding(1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(i)
    }

    /// "다음 그림 그리기": the main action while making a flipbook.
    private var nextButton: some View {
        Button(action: onNext) {
            HStack(spacing: 6) {
                Image(systemName: "pencil.and.outline")
                Image(systemName: "arrow.right")
            }
            .font(.system(size: compact ? 22 : 26, weight: .semibold))
            .frame(width: compact ? 72 : 96, height: buttonHeight)
        }
        .buttonStyle(StripButtonStyle(fill: Stage.sky, ink: Stage.onSky))
        .disabled(project.currentFrame >= project.frameCount - 1)
        .accessibilityLabel(Text("다음 그림 그리기"))
        .accessibilityInputLabels([Text("다음"), Text("다음 그림 그리기")])
        .accessibilityShowsLargeContentViewer()
        .popoverTip(nextTip, arrowEdge: .bottom)
    }

    /// Tuck the pages away for a bigger canvas.
    private var hideButton: some View {
        Button(action: onHide) {
            Image(systemName: "chevron.down")
                .font(.system(size: compact ? 20 : 24, weight: .bold))
                .frame(width: compact ? 44 : 56, height: buttonHeight)
        }
        .buttonStyle(StripButtonStyle(fill: Stage.stageLight, ink: Stage.stageInk))
        .accessibilityLabel(Text("재생 막대 숨기기"))
    }
}

/// A pill standing on the stage.
struct StripButtonStyle: ButtonStyle {
    var fill: Color
    var ink: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(ink)
            .background(Capsule().fill(fill))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

/// One page, small: white paper with what the kid drew on it.
/// Equatable, so a stroke on one page doesn't redraw every other page.
struct PageThumb: View, Equatable {
    let mask: FrameMask?

    var body: some View {
        Canvas { ctx, size in
            guard let mask else { return }
            ctx.drawMask(mask, in: CGRect(origin: .zero, size: size))
        }
        .background(Stage.paper)
        // The page is a picture, not text: it never mirrors in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
