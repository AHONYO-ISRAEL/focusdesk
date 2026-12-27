import Foundation

/// Lightweight, Codable snapshot shared between the FocusDeck app and its WidgetKit extension.
/// The main app remains the single source of truth; the widget only reads this snapshot
/// (and queues interactive task toggles for reconciliation).
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var generatedAt: Date
    public var weekNumber: Int
    public var weekStart: Date
    public var dateRangeLabel: String
    public var weekdayRaw: String
    public var weeklyProgress: Double
    public var dailyProgress: Double
    public var weeklyCompletedTasks: Int
    public var weeklyTotalTasks: Int
    public var dailyCompletedTasks: Int
    public var dailyTotalTasks: Int
    public var days: [WidgetDaySnapshot]
    public var weekActivities: [WidgetActivitySnapshot]
    public var todayActivities: [WidgetActivitySnapshot]
    public var displayName: String?

    public var suggestedActivity: WidgetActivitySnapshot? {
        todayActivities.first
    }

    public var nextSuggestedActivity: WidgetActivitySnapshot? {
        todayActivities.count > 1 ? todayActivities[1] : nil
    }

    public init(
        generatedAt: Date = .now,
        weekNumber: Int,
        weekStart: Date,
        dateRangeLabel: String,
        weekdayRaw: String,
        weeklyProgress: Double,
        dailyProgress: Double,
        weeklyCompletedTasks: Int,
        weeklyTotalTasks: Int,
        dailyCompletedTasks: Int,
        dailyTotalTasks: Int,
        days: [WidgetDaySnapshot],
        weekActivities: [WidgetActivitySnapshot],
        todayActivities: [WidgetActivitySnapshot],
        displayName: String? = nil
    ) {
        self.generatedAt = generatedAt
        self.weekNumber = weekNumber
        self.weekStart = weekStart
        self.dateRangeLabel = dateRangeLabel
        self.weekdayRaw = weekdayRaw
        self.weeklyProgress = weeklyProgress
        self.dailyProgress = dailyProgress
        self.weeklyCompletedTasks = weeklyCompletedTasks
        self.weeklyTotalTasks = weeklyTotalTasks
        self.dailyCompletedTasks = dailyCompletedTasks
        self.dailyTotalTasks = dailyTotalTasks
        self.days = days
        self.weekActivities = weekActivities
        self.todayActivities = todayActivities
        self.displayName = displayName
    }

    /// Empty snapshot used when no real user data has been synced yet (never shows fake sample data).
    public static func empty(for referenceDate: Date = .now) -> WidgetSnapshot {
        var cal = Calendar(identifier: .iso8601)
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        let weekStart = cal.dateInterval(of: .weekOfYear, for: referenceDate)?.start ?? cal.startOfDay(for: referenceDate)
        let weekEnd = cal.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        let range = "\(formatter.string(from: weekStart)) – \(formatter.string(from: weekEnd))"
        let labels = ["M", "T", "W", "T", "F", "S", "S"]
        let todayIdx = (cal.component(.weekday, from: referenceDate) + 5) % 7
        let weekdayNames = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        let days = labels.enumerated().map { idx, label in
            let date = cal.date(byAdding: .day, value: idx, to: weekStart) ?? weekStart
            return WidgetDaySnapshot(
                weekdayIndex: idx,
                tinyLabel: label,
                dayNumber: cal.component(.day, from: date),
                isToday: idx == todayIdx,
                accentHexes: [],
                allCompleted: false
            )
        }
        return WidgetSnapshot(
            generatedAt: referenceDate,
            weekNumber: cal.component(.weekOfYear, from: weekStart),
            weekStart: weekStart,
            dateRangeLabel: range,
            weekdayRaw: weekdayNames[todayIdx],
            weeklyProgress: 0,
            dailyProgress: 0,
            weeklyCompletedTasks: 0,
            weeklyTotalTasks: 0,
            dailyCompletedTasks: 0,
            dailyTotalTasks: 0,
            days: days,
            weekActivities: [],
            todayActivities: [],
            displayName: nil
        )
    }

    /// Returns a display-safe copy with `isToday` refreshed if the widget crosses midnight.
    public func adjusted(for referenceDate: Date) -> WidgetSnapshot {
        var copy = self
        var cal = Calendar(identifier: .iso8601)
        cal.firstWeekday = 2
        let refDay = cal.component(.day, from: referenceDate)
        copy.days = days.map { day in
            var d = day
            d.isToday = (day.dayNumber == refDay) && cal.isDate(referenceDate, equalTo: weekStart, toGranularity: .weekOfYear)
            return d
        }
        return copy
    }

    public static var placeholder: WidgetSnapshot {
        let tasks1 = [
            WidgetTaskSnapshot(id: UUID(), title: "Finish dashboard API", completed: true),
            WidgetTaskSnapshot(id: UUID(), title: "Auth improvements", completed: false),
        ]
        let tasks2 = [
            WidgetTaskSnapshot(id: UUID(), title: "ML lesson 3", completed: false),
        ]
        let a1 = WidgetActivitySnapshot(
            id: UUID(),
            weeklyActivityID: UUID(),
            title: "Courtya",
            icon: "hammer.fill",
            accentHex: "#A78BFA",
            progress: 0.5,
            completedTasks: 1,
            totalTasks: 2,
            isPinned: true,
            lastOpenedAt: .now,
            tasks: tasks1
        )
        let a2 = WidgetActivitySnapshot(
            id: UUID(),
            weeklyActivityID: UUID(),
            title: "Data Science",
            icon: "chart.xyaxis.line",
            accentHex: "#22D3EE",
            progress: 0.0,
            completedTasks: 0,
            totalTasks: 1,
            isPinned: false,
            lastOpenedAt: nil,
            tasks: tasks2
        )
        let a3 = WidgetActivitySnapshot(
            id: UUID(),
            weeklyActivityID: UUID(),
            title: "Blender",
            icon: "cube.fill",
            accentHex: "#F472B6",
            progress: 1.0,
            completedTasks: 1,
            totalTasks: 1,
            isPinned: false,
            lastOpenedAt: nil,
            tasks: []
        )
        let days = ["M", "T", "W", "T", "F", "S", "S"].enumerated().map { idx, label in
            WidgetDaySnapshot(
                weekdayIndex: idx,
                tinyLabel: label,
                dayNumber: 21 + idx,
                isToday: idx == 1,
                accentHexes: idx.isMultiple(of: 2) ? ["#A78BFA", "#22D3EE"] : ["#22D3EE"],
                allCompleted: idx == 6
            )
        }
        return WidgetSnapshot(
            weekNumber: 52,
            weekStart: .now,
            dateRangeLabel: "Dec 21 – Dec 27",
            weekdayRaw: "tuesday",
            weeklyProgress: 0.5,
            dailyProgress: 0.33,
            weeklyCompletedTasks: 2,
            weeklyTotalTasks: 4,
            dailyCompletedTasks: 1,
            dailyTotalTasks: 3,
            days: days,
            weekActivities: [a1, a2, a3],
            todayActivities: [a1, a2]
        )
    }
}

public struct WidgetDaySnapshot: Codable, Equatable, Identifiable, Sendable {
    public var id: Int { weekdayIndex }
    public var weekdayIndex: Int
    public var tinyLabel: String
    public var dayNumber: Int
    public var isToday: Bool
    public var accentHexes: [String]
    public var allCompleted: Bool

    public init(weekdayIndex: Int, tinyLabel: String, dayNumber: Int, isToday: Bool, accentHexes: [String], allCompleted: Bool) {
        self.weekdayIndex = weekdayIndex
        self.tinyLabel = tinyLabel
        self.dayNumber = dayNumber
        self.isToday = isToday
        self.accentHexes = accentHexes
        self.allCompleted = allCompleted
    }
}

public struct WidgetActivitySnapshot: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var weeklyActivityID: UUID
    public var title: String
    public var icon: String
    public var accentHex: String
    public var progress: Double
    public var completedTasks: Int
    public var totalTasks: Int
    public var isPinned: Bool
    public var lastOpenedAt: Date?
    public var tasks: [WidgetTaskSnapshot]

    public var hasIncompleteTasks: Bool {
        completedTasks < totalTasks
    }

    public init(
        id: UUID,
        weeklyActivityID: UUID,
        title: String,
        icon: String,
        accentHex: String,
        progress: Double,
        completedTasks: Int,
        totalTasks: Int,
        isPinned: Bool,
        lastOpenedAt: Date?,
        tasks: [WidgetTaskSnapshot]
    ) {
        self.id = id
        self.weeklyActivityID = weeklyActivityID
        self.title = title
        self.icon = icon
        self.accentHex = accentHex
        self.progress = progress
        self.completedTasks = completedTasks
        self.totalTasks = totalTasks
        self.isPinned = isPinned
        self.lastOpenedAt = lastOpenedAt
        self.tasks = tasks
    }
}

public struct WidgetTaskSnapshot: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var completed: Bool

    public init(id: UUID, title: String, completed: Bool) {
        self.id = id
        self.title = title
        self.completed = completed
    }
}

/// Pending task toggle written by interactive widgets and reconciled into SwiftData by the main app.
public struct PendingTaskToggle: Codable, Equatable, Sendable {
    public var taskID: UUID
    public var completed: Bool
    public var updatedAt: Date

    public init(taskID: UUID, completed: Bool, updatedAt: Date = .now) {
        self.taskID = taskID
        self.completed = completed
        self.updatedAt = updatedAt
    }
}

/// Shared App Group storage for widget snapshots and pending interactive task toggles.
/// Falls back to Application Support when running unbundled via SwiftPM (`swift run`).
public enum WidgetSnapshotStore {
    public static let appGroupID = "group.com.focusdeck.shared"
    private static let snapshotFilename = "widget-snapshot.json"
    private static let pendingTogglesFilename = "pending-task-toggles.json"

    public static var containerURL: URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return groupURL
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("FocusDeckShared", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var snapshotURL: URL {
        containerURL.appendingPathComponent(snapshotFilename)
    }

    public static var pendingTogglesURL: URL {
        containerURL.appendingPathComponent(pendingTogglesFilename)
    }

    public static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: snapshotURL, options: .atomic)
    }

    public static func load() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    /// Optimistically flips a task in the cached snapshot AND queues it for the main app to persist in SwiftData.
    public static func queueTaskToggle(taskID: UUID) -> WidgetSnapshot? {
        guard var snapshot = load() else { return nil }
        var newCompletedState: Bool?

        func toggle(in activities: inout [WidgetActivitySnapshot]) {
            for i in activities.indices {
                if let tIndex = activities[i].tasks.firstIndex(where: { $0.id == taskID }) {
                    let next = !activities[i].tasks[tIndex].completed
                    activities[i].tasks[tIndex].completed = next
                    newCompletedState = next
                    let done = activities[i].tasks.filter(\.completed).count
                    let total = activities[i].tasks.count
                    activities[i].completedTasks = done
                    activities[i].totalTasks = total
                    activities[i].progress = total == 0 ? 0 : Double(done) / Double(total)
                }
            }
        }

        toggle(in: &snapshot.weekActivities)
        toggle(in: &snapshot.todayActivities)

        guard let finalState = newCompletedState else { return snapshot }

        snapshot.weeklyCompletedTasks = snapshot.weekActivities.reduce(0) { $0 + $1.completedTasks }
        snapshot.weeklyTotalTasks = snapshot.weekActivities.reduce(0) { $0 + $1.totalTasks }
        snapshot.weeklyProgress = snapshot.weeklyTotalTasks == 0
            ? 0
            : Double(snapshot.weeklyCompletedTasks) / Double(snapshot.weeklyTotalTasks)

        snapshot.dailyCompletedTasks = snapshot.todayActivities.reduce(0) { $0 + $1.completedTasks }
        snapshot.dailyTotalTasks = snapshot.todayActivities.reduce(0) { $0 + $1.totalTasks }
        snapshot.dailyProgress = snapshot.dailyTotalTasks == 0
            ? 0
            : Double(snapshot.dailyCompletedTasks) / Double(snapshot.dailyTotalTasks)

        // Re-order today's suggestions so incomplete tasks stay prioritized.
        snapshot.todayActivities.sort(by: suggestionOrder)
        snapshot.generatedAt = .now
        save(snapshot)

        var pending = loadPendingToggles()
        pending.removeAll { $0.taskID == taskID }
        pending.append(PendingTaskToggle(taskID: taskID, completed: finalState))
        savePendingToggles(pending)

        return snapshot
    }

    private static func suggestionOrder(_ lhs: WidgetActivitySnapshot, _ rhs: WidgetActivitySnapshot) -> Bool {
        if lhs.hasIncompleteTasks != rhs.hasIncompleteTasks { return lhs.hasIncompleteTasks }
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
        let lDate = lhs.lastOpenedAt ?? .distantPast
        let rDate = rhs.lastOpenedAt ?? .distantPast
        if lDate != rDate { return lDate > rDate }
        return lhs.title < rhs.title
    }

    public static func loadPendingToggles() -> [PendingTaskToggle] {
        guard let data = try? Data(contentsOf: pendingTogglesURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PendingTaskToggle].self, from: data)) ?? []
    }

    public static func clearPendingToggles() {
        try? FileManager.default.removeItem(at: pendingTogglesURL)
    }

    private static func savePendingToggles(_ list: [PendingTaskToggle]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(list) else { return }
        try? data.write(to: pendingTogglesURL, options: .atomic)
    }
}
