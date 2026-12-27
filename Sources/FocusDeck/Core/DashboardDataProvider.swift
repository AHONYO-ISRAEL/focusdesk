import Foundation
import SwiftData

/// Read-only view-model snapshot for rendering Home without coupling directly to SwiftData or App Group state.
struct DashboardTaskItem: Identifiable, Equatable {
    let id: UUID
    var title: String
    var completed: Bool
}

struct DashboardActivityItem: Identifiable, Equatable {
    let id: UUID
    let activityID: UUID?
    var title: String
    var icon: String
    var accentHex: String
    var isPinned: Bool
    var resourceCount: Int
    var selectedDays: Set<Weekday>
    var tasks: [DashboardTaskItem]

    var completedCount: Int { tasks.filter(\.completed).count }
    var progress: Double { tasks.isEmpty ? 0 : Double(completedCount) / Double(tasks.count) }
}

struct DashboardDayItem: Identifiable, Equatable {
    let id: Int
    let weekday: Weekday
    let dayNumber: Int
    let isToday: Bool
    let accentHexes: [String]
    let allCompleted: Bool
}

struct DashboardSnapshot: Equatable {
    var displayName: String?
    var weekNumber: Int
    var dateRangeLabel: String
    var weeklyProgress: Double
    var dailyProgress: Double
    var weeklyCompletedTasks: Int
    var weeklyTotalTasks: Int
    var dailyCompletedTasks: Int
    var dailyTotalTasks: Int
    var days: [DashboardDayItem]
    var weekActivities: [DashboardActivityItem]
    var todayActivities: [DashboardActivityItem]
    var isPreview: Bool
}

@MainActor
protocol DashboardDataProviding {
    var isPreview: Bool { get }
    func loadSnapshot(for weekStart: Date, selectedDay: Weekday) -> DashboardSnapshot
}

/// Reads live user data from SwiftData without mutating or seeding anything.
@MainActor
final class LiveDashboardProvider: DashboardDataProviding {
    let isPreview = false
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func loadSnapshot(for weekStart: Date, selectedDay: Weekday) -> DashboardSnapshot {
        let profile = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first
        let plan = Week.findPlan(for: weekStart, in: context)

        let weekItems: [DashboardActivityItem] = (plan?.sortedConnections ?? []).compactMap(Self.mapConnection)
        let todayItems: [DashboardActivityItem] = (plan?.connections(on: selectedDay) ?? []).compactMap(Self.mapConnection)

        let wDone = weekItems.reduce(0) { $0 + $1.completedCount }
        let wTotal = weekItems.reduce(0) { $0 + $1.tasks.count }
        let dDone = todayItems.reduce(0) { $0 + $1.completedCount }
        let dTotal = todayItems.reduce(0) { $0 + $1.tasks.count }

        let days = Weekday.allCases.map { day in
            let date = Week.calendar.date(byAdding: .day, value: day.index, to: Week.start(of: weekStart)) ?? weekStart
            let dayConns = plan?.connections(on: day) ?? []
            return DashboardDayItem(
                id: day.index,
                weekday: day,
                dayNumber: Calendar.current.component(.day, from: date),
                isToday: Week.isSameWeek(weekStart, Week.start) && day == Weekday.today,
                accentHexes: dayConns.prefix(4).map { $0.activity?.accentHex ?? Theme.primaryHex },
                allCompleted: !dayConns.isEmpty && dayConns.allSatisfy { !$0.tasks.isEmpty && $0.progress >= 1 }
            )
        }

        return DashboardSnapshot(
            displayName: profile?.name,
            weekNumber: Week.weekNumber(for: weekStart),
            dateRangeLabel: Week.dateRange(for: weekStart),
            weeklyProgress: wTotal == 0 ? 0 : Double(wDone) / Double(wTotal),
            dailyProgress: dTotal == 0 ? 0 : Double(dDone) / Double(dTotal),
            weeklyCompletedTasks: wDone,
            weeklyTotalTasks: wTotal,
            dailyCompletedTasks: dDone,
            dailyTotalTasks: dTotal,
            days: days,
            weekActivities: weekItems,
            todayActivities: todayItems,
            isPreview: false
        )
    }

    private static func mapConnection(_ conn: WeeklyActivity) -> DashboardActivityItem? {
        guard let activity = conn.activity else { return nil }
        return DashboardActivityItem(
            id: conn.id,
            activityID: activity.id,
            title: activity.title,
            icon: activity.icon ?? "folder.fill",
            accentHex: activity.accentHex ?? Theme.primaryHex,
            isPinned: activity.isPinned,
            resourceCount: activity.workspace?.resources.count ?? 0,
            selectedDays: conn.selectedDaysSet,
            tasks: conn.sortedTasks.map { DashboardTaskItem(id: $0.id, title: $0.title, completed: $0.completed) }
        )
    }
}

/// Strictly in-memory read-only preview provider.
/// Never inserts into SwiftData, never writes to App Group, never triggers notifications, never launches resources.
@MainActor
final class PreviewDashboardProvider: DashboardDataProviding {
    let isPreview = true

    func loadSnapshot(for weekStart: Date, selectedDay: Weekday) -> DashboardSnapshot {
        let a1 = DashboardActivityItem(
            id: UUID(),
            activityID: nil,
            title: "Product Design",
            icon: "paintbrush.fill",
            accentHex: "#A78BFA",
            isPinned: true,
            resourceCount: 4,
            selectedDays: [.monday, .wednesday, .friday],
            tasks: [
                DashboardTaskItem(id: UUID(), title: "Refine navigation flows", completed: true),
                DashboardTaskItem(id: UUID(), title: "Review dark-mode contrast", completed: true),
                DashboardTaskItem(id: UUID(), title: "Prototype onboarding cards", completed: false),
            ]
        )
        let a2 = DashboardActivityItem(
            id: UUID(),
            activityID: nil,
            title: "Deep Research",
            icon: "brain.head.profile",
            accentHex: "#22D3EE",
            isPinned: false,
            resourceCount: 3,
            selectedDays: [.tuesday, .thursday],
            tasks: [
                DashboardTaskItem(id: UUID(), title: "Read two benchmark papers", completed: true),
                DashboardTaskItem(id: UUID(), title: "Summarize key takeaways", completed: false),
            ]
        )
        let a3 = DashboardActivityItem(
            id: UUID(),
            activityID: nil,
            title: "3D Studio",
            icon: "cube.fill",
            accentHex: "#F472B6",
            isPinned: false,
            resourceCount: 2,
            selectedDays: [.wednesday, .saturday, .sunday],
            tasks: [
                DashboardTaskItem(id: UUID(), title: "Block out lighting study", completed: false),
            ]
        )
        let a4 = DashboardActivityItem(
            id: UUID(),
            activityID: nil,
            title: "Writing",
            icon: "book.fill",
            accentHex: "#FBBF24",
            isPinned: false,
            resourceCount: 2,
            selectedDays: [.monday, .friday],
            tasks: [
                DashboardTaskItem(id: UUID(), title: "Draft weekly reflection", completed: true),
            ]
        )

        let all = [a1, a2, a3, a4]
        let todayItems = all.filter { $0.selectedDays.contains(selectedDay) }
        let effectiveToday = todayItems.isEmpty ? [a1, a2] : todayItems

        let wDone = all.reduce(0) { $0 + $1.completedCount }
        let wTotal = all.reduce(0) { $0 + $1.tasks.count }
        let dDone = effectiveToday.reduce(0) { $0 + $1.completedCount }
        let dTotal = effectiveToday.reduce(0) { $0 + $1.tasks.count }

        let days = Weekday.allCases.map { day in
            let date = Week.calendar.date(byAdding: .day, value: day.index, to: Week.start(of: weekStart)) ?? weekStart
            let active = all.filter { $0.selectedDays.contains(day) }
            return DashboardDayItem(
                id: day.index,
                weekday: day,
                dayNumber: Calendar.current.component(.day, from: date),
                isToday: day == selectedDay,
                accentHexes: active.map(\.accentHex),
                allCompleted: !active.isEmpty && active.allSatisfy { $0.progress >= 1 }
            )
        }

        return DashboardSnapshot(
            displayName: nil,
            weekNumber: Week.weekNumber(for: weekStart),
            dateRangeLabel: Week.dateRange(for: weekStart),
            weeklyProgress: wTotal == 0 ? 0 : Double(wDone) / Double(wTotal),
            dailyProgress: dTotal == 0 ? 0 : Double(dDone) / Double(dTotal),
            weeklyCompletedTasks: wDone,
            weeklyTotalTasks: wTotal,
            dailyCompletedTasks: dDone,
            dailyTotalTasks: dTotal,
            days: days,
            weekActivities: all,
            todayActivities: effectiveToday,
            isPreview: true
        )
    }
}
