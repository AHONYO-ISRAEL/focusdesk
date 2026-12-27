import AppKit
import Foundation
import SwiftUI

struct NavigationEntry: Equatable {
    var section: Section
    var activityID: UUID?
    var returnLabel: String
    var monthKey: MonthKey?
    var weekStart: Date?
}

/// Centralized back/forward navigation history coordinator supporting toolbar buttons,
/// keyboard shortcuts (⌘[ / ⌘]), deep links, and safe two-finger horizontal swipe gestures.
@MainActor @Observable final class NavigationHistoryCoordinator {
    static let shared = NavigationHistoryCoordinator()
    nonisolated static let trackpadGesturesKey = "focusdeck.navigation.trackpadGestures"

    var trackpadGesturesEnabled: Bool {
        didSet { UserDefaults.standard.set(trackpadGesturesEnabled, forKey: Self.trackpadGesturesKey) }
    }

    private(set) var backStack: [NavigationEntry] = []
    private(set) var forwardStack: [NavigationEntry] = []
    private(set) var current: NavigationEntry = NavigationEntry(
        section: .home,
        activityID: nil,
        returnLabel: "Home",
        monthKey: MonthKey.current(),
        weekStart: Week.start
    )

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    private init() {
        self.trackpadGesturesEnabled = UserDefaults.standard.object(forKey: Self.trackpadGesturesKey) as? Bool ?? true
    }

    func navigate(to entry: NavigationEntry) {
        guard entry != current else { return }
        backStack.append(current)
        if backStack.count > 40 { backStack.removeFirst() }
        forwardStack.removeAll()
        current = entry
    }

    func updateContext(monthKey: MonthKey? = nil, weekStart: Date? = nil) {
        if let monthKey { current.monthKey = monthKey }
        if let weekStart { current.weekStart = weekStart }
    }

    func goBack() -> NavigationEntry? {
        guard let previous = backStack.popLast() else { return nil }
        forwardStack.append(current)
        current = previous
        return previous
    }

    func goForward() -> NavigationEntry? {
        guard let next = forwardStack.popLast() else { return nil }
        backStack.append(current)
        current = next
        return next
    }
}

/// Lightweight AppKit scroll-event monitor for two-finger horizontal back/forward navigation.
/// Ignores events over horizontal `NSScrollView`s or vertical scrolling to avoid conflicts.
final class TrackpadSwipeMonitor {
    private var monitor: Any?
    private var accumulatedX: CGFloat = 0
    private var triggered = false
    private let onSwipeBack: () -> Void
    private let onSwipeForward: () -> Void

    init(onSwipeBack: @escaping () -> Void, onSwipeForward: @escaping () -> Void) {
        self.onSwipeBack = onSwipeBack
        self.onSwipeForward = onSwipeForward
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        stop()
    }

    private func handle(_ event: NSEvent) {
        let enabled = UserDefaults.standard.object(forKey: NavigationHistoryCoordinator.trackpadGesturesKey) as? Bool ?? true
        guard enabled else { return }
        guard event.hasPreciseScrollingDeltas else { return }

        // Ignore vertical scrolls and events inside horizontal scroll views (e.g. carousels/calendars).
        if let window = event.window,
           let contentView = window.contentView {
            let loc = contentView.convert(event.locationInWindow, from: nil)
            if let hit = contentView.hitTest(loc), isInsideHorizontalScrollView(hit) {
                return
            }
        }

        if event.phase == .began {
            accumulatedX = 0
            triggered = false
        }

        guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) * 1.4 else { return }
        accumulatedX += event.scrollingDeltaX

        let threshold: CGFloat = 95
        if !triggered {
            if accumulatedX > threshold {
                triggered = true
                Task { @MainActor [weak self] in self?.onSwipeBack() }
            } else if accumulatedX < -threshold {
                triggered = true
                Task { @MainActor [weak self] in self?.onSwipeForward() }
            }
        }

        if event.phase == .ended || event.phase == .cancelled {
            accumulatedX = 0
            triggered = false
        }
    }

    private func isInsideHorizontalScrollView(_ view: NSView) -> Bool {
        var current: NSView? = view
        while let v = current {
            if let sv = v as? NSScrollView, sv.hasHorizontalScroller {
                if let doc = sv.documentView, doc.frame.width > sv.contentView.bounds.width + 2 {
                    return true
                }
            }
            current = v.superview
        }
        return false
    }
}
