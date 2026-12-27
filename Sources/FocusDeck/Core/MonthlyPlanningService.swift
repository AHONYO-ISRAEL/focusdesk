import Foundation
import SwiftData

/// Pure Codable snapshot stored on `MonthlyReview.snapshotData` so saved reviews stay immutable
/// even if activities, plans, or tasks change later.
struct MonthlyReviewSnapshot: Codable, Equatable {
    struct ObjectiveProgressItem: Codable, Equatable, Identifiable {
        var id: UUID
        var title: String
        var statusRaw: String
        var completedTasks: Int
        var totalTasks: Int
        var activityTitle: String?
    }

    struct ActivityDistributionItem: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var accentHex: String
        var sessionsCount: Int
        var completedTasksCount: Int
    }

    var year: Int
    var month: Int
    var monthLabel: String
    var totalObjectives: Int
    var completedObjectives: Int
    var inProgressObjectives: Int
    var pausedObjectives: Int
    var cancelledObjectives: Int
    var notStartedObjectives: Int
    var weeklyTasksCompleted: Int
    var sessionsRecorded: Int
    var activitiesWorkedOn: Int
    var importantCompletedTasks: [String]
    var objectiveProgress: [ObjectiveProgressItem]
    var weeksWithCompletedTasks: Int
    var totalWeeksInMonth: Int
    var activityDistribution: [ActivityDistributionItem]
}

struct ObjectiveProgress: Equatable {
    let completed: Int
    let total: Int

    var isTracked: Bool { total > 0 }
    var fraction: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    var percentage: Int { Int(round(fraction * 100)) }
}

struct MonthKey: Equatable, Hashable {
    var year: Int
    var month: Int // 1...12

    static func current(calendar: Calendar = .current) -> MonthKey {
        let comps = calendar.dateComponents([.year, .month], from: .now)
        return MonthKey(year: comps.year ?? 2026, month: comps.month ?? 1)
    }

    static func from(_ date: Date, calendar: Calendar = .current) -> MonthKey {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return MonthKey(year: comps.year ?? 2026, month: comps.month ?? 1)
    }

    func shifted(byMonths delta: Int, calendar: Calendar = .current) -> MonthKey {
        let base = startDate(calendar: calendar)
        let next = calendar.date(byAdding: .month, value: delta, to: base) ?? base
        return MonthKey.from(next, calendar: calendar)
    }

    func startDate(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }

    func endDate(calendar: Calendar = .current) -> Date {
        let start = startDate(calendar: calendar)
        guard let next = calendar.date(byAdding: .month, value: 1, to: start) else { return start }
        return calendar.date(byAdding: .second, value: -1, to: next) ?? start
    }

    var label: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: startDate())
    }

    var shortLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        return formatter.string(from: startDate())
    }

    /// True once the calendar month has completely ended relative to `now`.
    func hasEnded(relativeTo now: Date = .now, calendar: Calendar = .current) -> Bool {
        now > endDate(calendar: calendar)
    }

    func isCurrent(relativeTo now: Date = .now, calendar: Calendar = .current) -> Bool {
        self == MonthKey.from(now, calendar: calendar)
    }

    /// Generates the full grid of dates covering the month, padded to whole weeks respecting `Week.firstWeekday`.
    func calendarGridDates() -> [Date] {
        var cal = Calendar.current
        cal.firstWeekday = Week.firstWeekday

        let firstOfMonth = startDate(calendar: cal)
        guard let monthRange = cal.range(of: .day, in: .month, for: firstOfMonth) else { return [] }
        let lastOfMonth = cal.date(byAdding: .day, value: monthRange.count - 1, to: firstOfMonth) ?? firstOfMonth

        let startWeekday = cal.component(.weekday, from: firstOfMonth)
        let leadingOffset = (startWeekday - cal.firstWeekday + 7) % 7
        let gridStart = cal.date(byAdding: .day, value: -leadingOffset, to: firstOfMonth) ?? firstOfMonth

        let endWeekday = cal.component(.weekday, from: lastOfMonth)
        let trailingOffset = (6 - ((endWeekday - cal.firstWeekday + 7) % 7))
        let gridEnd = cal.date(byAdding: .day, value: trailingOffset, to: lastOfMonth) ?? lastOfMonth

        var dates: [Date] = []
        var cursor = gridStart
        while cursor <= gridEnd {
            dates.append(cursor)
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return dates
    }

    static var orderedWeekdaySymbols: [String] {
        let labels = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let start = max(0, min(6, Week.firstWeekday - 1))
        return (0..<7).map { labels[(start + $0) % 7] }
    }
}

@MainActor enum MonthlyPlanningService {
    static func findPlan(for key: MonthKey, in ctx: ModelContext) -> MonthlyPlan? {
        let plans = (try? ctx.fetch(FetchDescriptor<MonthlyPlan>())) ?? []
        return plans.first { $0.year == key.year && $0.month == key.month }
    }

    /// Explicit user action only — never called automatically when browsing a month.
    static func createPlan(for key: MonthKey, intention: String? = nil, in ctx: ModelContext) -> MonthlyPlan {
        if let existing = findPlan(for: key, in: ctx) { return existing }
        let trimmed = intention?.trimmingCharacters(in: .whitespacesAndNewlines)
        let plan = MonthlyPlan(year: key.year, month: key.month, intention: trimmed?.isEmpty == true ? nil : trimmed)
        ctx.insert(plan)
        try? ctx.save()
        return plan
    }

    static func findReview(for key: MonthKey, in ctx: ModelContext) -> MonthlyReview? {
        let reviews = (try? ctx.fetch(FetchDescriptor<MonthlyReview>())) ?? []
        return reviews.first { $0.year == key.year && $0.month == key.month }
    }

    /// Derived progress strictly from explicitly linked `WeeklyTask` records.
    static func progress(for objective: MonthlyObjective, allTasks: [WeeklyTask]) -> ObjectiveProgress {
        let linked = allTasks.filter { $0.monthlyObjectiveID == objective.id }
        let done = linked.filter(\.completed).count
        return ObjectiveProgress(completed: done, total: linked.count)
    }

    static func linkedTasks(for objective: MonthlyObjective, allTasks: [WeeklyTask]) -> [WeeklyTask] {
        allTasks
            .filter { $0.monthlyObjectiveID == objective.id }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// Deleting an objective deliberately preserves all linked weekly tasks (only clears their link).
    static func deleteObjective(_ objective: MonthlyObjective, in ctx: ModelContext) {
        let allTasks = (try? ctx.fetch(FetchDescriptor<WeeklyTask>())) ?? []
        for task in allTasks where task.monthlyObjectiveID == objective.id {
            task.monthlyObjectiveID = nil
            task.updatedAt = .now
        }
        objective.monthlyPlan?.updatedAt = .now
        ctx.delete(objective)
        try? ctx.save()
    }

    /// Creates a new objective in the target month without deleting or mutating the original.
    static func carryForward(
        _ objective: MonthlyObjective,
        to targetMonth: MonthKey,
        in ctx: ModelContext
    ) -> MonthlyObjective {
        let targetPlan = createPlan(for: targetMonth, in: ctx)
        let nextOrder = (targetPlan.objectives.map(\.displayOrder).max() ?? -1) + 1
        let copy = MonthlyObjective(
            monthlyPlan: targetPlan,
            title: objective.title,
            description: objective.objectiveDescription,
            status: .notStarted,
            priority: objective.priority,
            targetDate: nil,
            activityID: objective.activityID,
            displayOrder: nextOrder
        )
        ctx.insert(copy)
        targetPlan.objectives.append(copy)
        targetPlan.updatedAt = .now
        try? ctx.save()
        return copy
    }

    /// Builds an automatic factual recap strictly from recorded SwiftData data.
    static func generateSnapshot(for key: MonthKey, in ctx: ModelContext) -> MonthlyReviewSnapshot {
        let cal = Calendar.current
        let start = key.startDate(calendar: cal)
        let end = key.endDate(calendar: cal)

        let plan = findPlan(for: key, in: ctx)
        let objectives = plan?.sortedObjectives ?? []
        let allTasks = (try? ctx.fetch(FetchDescriptor<WeeklyTask>())) ?? []
        let allSessions = (try? ctx.fetch(FetchDescriptor<ActivitySession>())) ?? []
        let allActivities = (try? ctx.fetch(FetchDescriptor<Activity>())) ?? []
        let activityByID = Dictionary(uniqueKeysWithValues: allActivities.map { ($0.id, $0) })

        let completedTasksInMonth = allTasks.filter { task in
            guard task.completed, let doneAt = task.completedAt else { return false }
            return doneAt >= start && doneAt <= end
        }

        let sessionsInMonth = allSessions.filter { s in
            s.startedAt >= start && s.startedAt <= end
        }

        var activityStats: [UUID: (sessions: Int, tasks: Int)] = [:]
        for s in sessionsInMonth {
            if let id = s.activity?.id {
                var entry = activityStats[id] ?? (0, 0)
                entry.sessions += 1
                activityStats[id] = entry
            }
        }
        for t in completedTasksInMonth {
            if let id = t.weeklyActivity?.activity?.id {
                var entry = activityStats[id] ?? (0, 0)
                entry.tasks += 1
                activityStats[id] = entry
            }
        }

        let distribution: [MonthlyReviewSnapshot.ActivityDistributionItem] = activityStats
            .compactMap { id, stats in
                guard let act = activityByID[id] else { return nil }
                return .init(
                    id: id.uuidString,
                    title: act.title,
                    accentHex: act.accentHex ?? Theme.primaryHex,
                    sessionsCount: stats.sessions,
                    completedTasksCount: stats.tasks
                )
            }
            .sorted { ($0.completedTasksCount + $0.sessionsCount) > ($1.completedTasksCount + $1.sessionsCount) }

        let objItems: [MonthlyReviewSnapshot.ObjectiveProgressItem] = objectives.map { obj in
            let p = progress(for: obj, allTasks: allTasks)
            return .init(
                id: obj.id,
                title: obj.title,
                statusRaw: obj.statusRaw,
                completedTasks: p.completed,
                totalTasks: p.total,
                activityTitle: obj.activityID.flatMap { activityByID[$0]?.title }
            )
        }

        let weeksSet = Set(completedTasksInMonth.compactMap { task -> Int? in
            guard let d = task.completedAt else { return nil }
            return Week.weekNumber(for: d)
        })

        let gridDates = key.calendarGridDates()
        let totalWeeks = max(1, gridDates.count / 7)

        return MonthlyReviewSnapshot(
            year: key.year,
            month: key.month,
            monthLabel: key.label,
            totalObjectives: objectives.count,
            completedObjectives: objectives.filter { $0.status == .completed }.count,
            inProgressObjectives: objectives.filter { $0.status == .inProgress }.count,
            pausedObjectives: objectives.filter { $0.status == .paused }.count,
            cancelledObjectives: objectives.filter { $0.status == .cancelled }.count,
            notStartedObjectives: objectives.filter { $0.status == .notStarted }.count,
            weeklyTasksCompleted: completedTasksInMonth.count,
            sessionsRecorded: sessionsInMonth.count,
            activitiesWorkedOn: activityStats.count,
            importantCompletedTasks: completedTasksInMonth.prefix(8).map(\.title),
            objectiveProgress: objItems,
            weeksWithCompletedTasks: weeksSet.count,
            totalWeeksInMonth: totalWeeks,
            activityDistribution: distribution
        )
    }

    static func encodeSnapshot(_ snapshot: MonthlyReviewSnapshot) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(snapshot)
    }

    static func decodeSnapshot(_ data: Data?) -> MonthlyReviewSnapshot? {
        guard let data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(MonthlyReviewSnapshot.self, from: data)
    }
}
