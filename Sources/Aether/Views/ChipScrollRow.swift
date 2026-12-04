import AppKit
import SwiftUI

/// A horizontal row that shows it can scroll: soft fades and arrow buttons appear on the side
/// that has more, and a mouse wheel scrolls it sideways (trackpads already do). 0.62.
struct ChipScrollRow<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @StateObject private var scroller = ChipScroller()

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) { content() }
                .padding(.vertical, 2)
                .background(ChipScrollBridge(scroller: scroller))
        }
        .mask(
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(scroller.canScrollLeft ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 36)
                Color.black
                LinearGradient(colors: [.black, .black.opacity(scroller.canScrollRight ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 36)
            }
        )
        .overlay(alignment: .leading) {
            if scroller.canScrollLeft { arrow("chevron.left", label: "Show earlier filters") { scroller.page(-1) } }
        }
        .overlay(alignment: .trailing) {
            if scroller.canScrollRight { arrow("chevron.right", label: "Show more filters") { scroller.page(1) } }
        }
    }

    private func arrow(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(GlassIconButtonStyle(size: 28))
            .help(Text(label))
            .accessibilityLabel(Text(label))
            .transition(.opacity)
    }
}

/// Watches the row's scroll position and scrolls it by a page or by the mouse wheel.
@MainActor
final class ChipScroller: ObservableObject {
    @Published private(set) var canScrollLeft = false
    @Published private(set) var canScrollRight = false
    weak var scrollView: NSScrollView?

    func update() {
        guard let scrollView, let document = scrollView.documentView else { return }
        let edges = Self.edges(offset: scrollView.contentView.bounds.minX,
                               visibleWidth: scrollView.contentView.bounds.width,
                               contentWidth: document.frame.width)
        if edges.left != canScrollLeft { canScrollLeft = edges.left }
        if edges.right != canScrollRight { canScrollRight = edges.right }
    }

    /// Whether there is more content to the left and to the right (with a 1-point tolerance).
    nonisolated static func edges(offset: CGFloat, visibleWidth: CGFloat, contentWidth: CGFloat) -> (left: Bool, right: Bool) {
        let maxOffset = max(0, contentWidth - visibleWidth)
        return (offset > 1, offset < maxOffset - 1)
    }

    /// The offset after moving by `delta`, kept inside the content.
    nonisolated static func clamped(_ offset: CGFloat, visibleWidth: CGFloat, contentWidth: CGFloat) -> CGFloat {
        min(max(0, offset), max(0, contentWidth - visibleWidth))
    }

    /// Scrolls most of a visible width left (-1) or right (1).
    func page(_ direction: CGFloat) {
        guard let scrollView else { return }
        scroll(by: direction * scrollView.contentView.bounds.width * 0.8,
               animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func scroll(by delta: CGFloat, animated: Bool) {
        guard let scrollView, let document = scrollView.documentView else { return }
        let clip = scrollView.contentView
        let target = Self.clamped(clip.bounds.minX + delta, visibleWidth: clip.bounds.width, contentWidth: document.frame.width)
        let point = NSPoint(x: target, y: clip.bounds.minY)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                context.allowsImplicitAnimation = true
                clip.animator().setBoundsOrigin(point)
            } completionHandler: { [weak scrollView] in
                MainActor.assumeIsolated {
                    if let scrollView { scrollView.reflectScrolledClipView(scrollView.contentView) }
                    self.update()
                }
            }
        } else {
            clip.scroll(to: point)
            scrollView.reflectScrolledClipView(clip)
            update()
        }
    }
}

/// An invisible view inside the row's content that finds the enclosing scroll view.
private struct ChipScrollBridge: NSViewRepresentable {
    let scroller: ChipScroller
    func makeNSView(context: Context) -> ChipScrollBridgeView { ChipScrollBridgeView(scroller: scroller) }
    func updateNSView(_ view: ChipScrollBridgeView, context: Context) {
        DispatchQueue.main.async { view.scroller.update() }
    }
}

private final class ChipScrollBridgeView: NSView {
    let scroller: ChipScroller
    private var observers: [NSObjectProtocol] = []
    private var wheelMonitor: Any?

    init(scroller: ChipScroller) {
        self.scroller = scroller
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        detach()
        guard window != nil, let scrollView = enclosingScrollView else { return }
        scroller.scrollView = scrollView
        scrollView.contentView.postsBoundsChangedNotifications = true
        observers.append(NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: scrollView.contentView, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.scroller.update() } })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification, object: scrollView, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.scroller.update() } })
        // A mouse wheel only scrolls up and down; over this row it scrolls sideways instead.
        wheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // Return a Bool (Sendable) from the main-actor closure, not the NSEvent itself.
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, let scrollView = self.scroller.scrollView, event.window === self.window,
                      !event.hasPreciseScrollingDeltas, event.scrollingDeltaX == 0, event.scrollingDeltaY != 0,
                      scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil)),
                      self.scroller.canScrollLeft || self.scroller.canScrollRight else { return false }
                self.scroller.scroll(by: -event.scrollingDeltaY * 12, animated: false)
                return true
            }
            return handled ? nil : event
        }
        DispatchQueue.main.async { [weak self] in self?.scroller.update() }
    }

    private func detach() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        if let wheelMonitor { NSEvent.removeMonitor(wheelMonitor) }
        wheelMonitor = nil
    }

    override func removeFromSuperview() {
        detach()
        super.removeFromSuperview()
    }
}
