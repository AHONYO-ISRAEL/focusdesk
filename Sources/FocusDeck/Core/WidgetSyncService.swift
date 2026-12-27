import Foundation
import SwiftData
import WidgetKit
import FocusDeckShared

/// Reconciles pending interactive widget task toggles into SwiftData and exports
/// a lightweight Codable snapshot to the shared App Group container.
@MainActor enum WidgetSyncService {
    private static var debounceTask: Task<Void, Never>?
    private static var lastSnapshot: WidgetSnapshot?

    /// Applies any task completions queued by interactive widgets while the app was inactive.
    static func reconcilePendingToggles(in ctx: ModelContext) {
        let pending = WidgetSnapshotStore.loadPendingToggles()
        guard !pending.isEmpty else { return }

        let allTasks = (try? ctx.fetch(FetchDescriptor<WeeklyTask>())) ?? []
        let byID = Dictionary(uniqueKeysWithValues: allTasks.map { ($0.id, $0) })

        var changed = false
        for toggle in pending {
            if let task = byID[toggle.taskID], task.completed != toggle.completed {
                task.setCompleted(toggle.completed)
                changed = true
            }
        }
        WidgetSnapshotStore.clearPendingToggles()
        if changed {
            try? ctx.save()
        }
    }

    /// Coalesces rapid SwiftData saves before writing the snapshot and reloading WidgetKit timelines.
    static func scheduleSync(in ctx: ModelContext, delay: Duration = .milliseconds(450)) {
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            sync(in: ctx)
        }
    }

    /// Rebuilds the widget snapshot from SwiftData and requests a WidgetKit timeline refresh only if meaningful state changed.
    static func sync(in ctx: ModelContext, forceReload: Bool = false) {
        let plan = Week.findPlan(for: Week.start, in: ctx)
        let profile = (try? ctx.fetch(FetchDescriptor<UserProfile>()))?.first
        let snapshot = buildSnapshot(from: plan, displayName: profile?.name)

        let changed = forceReload || !semanticallyEqual(lastSnapshot, snapshot)
        lastSnapshot = snapshot
        WidgetSnapshotStore.save(snapshot)
        if changed {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private static func semanticallyEqual(_ lhs: WidgetSnapshot?, _ rhs: WidgetSnapshot) -> Bool {
        guard var l = lhs else { return false }
        var r = rhs
        // Ignore generatedAt timestamp when checking whether widget contents actually changed.
        l.generatedAt = .distantPast
        r.generatedAt = .distantPast
        return l == r
    }

    static func buildSnapshot(from plan: WeeklyPlan?, displayName: String? = nil) -> WidgetSnapshot {
        let weekStart = Week.start
        let weekNumber = Week.weekNumber(for: weekStart)
        let dateRange = Week.dateRange(for: weekStart)
        let today = Weekday.today

        let sortedWeekConnections: [WeeklyActivity] = (plan?.sortedConnections ?? []).sorted(by: prioritySort)
        let sortedTodayConnections: [WeeklyActivity] = (plan?.connections(on: today) ?? []).sorted(by: prioritySort)

        let weekItems = sortedWeekConnections.compactMap(mapActivitySnapshot)
        let todayItems = sortedTodayConnections.compactMap(mapActivitySnapshot)

        let weeklyCompleted = sortedWeekConnections.reduce(0) { $0 + $1.completedTaskCount }
        let weeklyTotal = sortedWeekConnections.reduce(0) { $0 + $1.tasks.count }
        let weeklyProgress = plan?.progress ?? 0

        let dailyCompleted = sortedTodayConnections.reduce(0) { $0 + $1.completedTaskCount }
        let dailyTotal = sortedTodayConnections.reduce(0) { $0 + $1.tasks.count }
        let dailyProgress = dailyTotal == 0 ? 0 : Double(dailyCompleted) / Double(dailyTotal)

        let days: [WidgetDaySnapshot] = Weekday.allCases.map { day in
            let date = Week.calendar.date(byAdding: .day, value: day.index, to: weekStart) ?? weekStart
            let dayNumber = Calendar.current.component(.day, from: date)
            let dayConns = plan?.connections(on: day) ?? []
            let accents = dayConns.prefix(4).map { $0.activity?.accentHex ?? Theme.primaryHex }
            let allDone = !dayConns.isEmpty && dayConns.allSatisfy { !$0.tasks.isEmpty && $0.progress >= 1 }
            return WidgetDaySnapshot(
                weekdayIndex: day.index,
                tinyLabel: day.tinyLabel,
                dayNumber: dayNumber,
                isToday: day == today,
                accentHexes: accents,
                allCompleted: allDone
            )
        }

        return WidgetSnapshot(
            generatedAt: .now,
            weekNumber: weekNumber,
            weekStart: weekStart,
            dateRangeLabel: dateRange,
            weekdayRaw: today.rawValue,
            weeklyProgress: weeklyProgress,
            dailyProgress: dailyProgress,
            weeklyCompletedTasks: weeklyCompleted,
            weeklyTotalTasks: weeklyTotal,
            dailyCompletedTasks: dailyCompleted,
            dailyTotalTasks: dailyTotal,
            days: days,
            weekActivities: weekItems,
            todayActivities: todayItems,
            displayName: displayName
        )
    }

    /// Prioritize incomplete tasks -> pinned -> recently used -> alphabetical.
    private static func prioritySort(_ lhs: WeeklyActivity, _ rhs: WeeklyActivity) -> Bool {
        let lIncomplete = lhs.tasks.contains { !$0.completed }
        let rIncomplete = rhs.tasks.contains { !$0.completed }
        if lIncomplete != rIncomplete { return lIncomplete }

        let lPin = lhs.activity?.isPinned ?? false
        let rPin = rhs.activity?.isPinned ?? false
        if lPin != rPin { return lPin }

        let lDate = lhs.activity?.lastOpenedAt ?? .distantPast
        let rDate = rhs.activity?.lastOpenedAt ?? .distantPast
        if lDate != rDate { return lDate > rDate }

        return (lhs.activity?.title ?? "") < (rhs.activity?.title ?? "")
    }

    private static func mapActivitySnapshot(_ conn: WeeklyActivity) -> WidgetActivitySnapshot? {
        guard let activity = conn.activity else { return nil }
        let tasks = conn.sortedTasks.map {
            WidgetTaskSnapshot(id: $0.id, title: $0.title, completed: $0.completed)
        }
        return WidgetActivitySnapshot(
            id: activity.id,
            weeklyActivityID: conn.id,
            title: activity.title,
            icon: activity.icon ?? "folder.fill",
            accentHex: activity.accentHex ?? Theme.primaryHex,
            progress: conn.progress,
            completedTasks: conn.completedTaskCount,
            totalTasks: conn.tasks.count,
            isPinned: activity.isPinned,
            lastOpenedAt: activity.lastOpenedAt,
            tasks: tasks
        )
    }
}

/// Observable router for `focusdeck://` deep links originating from Desktop Widgets or external triggers.
@MainActor @Observable final class WidgetDeepLinkRouter {
    static let shared = WidgetDeepLinkRouter()
    var pendingLink: WidgetDeepLink?

    func handle(_ url: URL) {
        guard let link = WidgetDeepLink.parse(url) else { return }
        pendingLink = link
    }

    func consume() -> WidgetDeepLink? {
        defer { pendingLink = nil }
        return pendingLink
    }
}
