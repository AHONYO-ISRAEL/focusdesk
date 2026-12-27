import Foundation
import SwiftData

enum ActivityStatus: String, Codable { case planned, inProgress, completed, carriedForward }

enum ResourceType: String, Codable, CaseIterable {
    case application, file, folder, website, note, terminalProfile, shortcut
    var label: String {
        switch self {
        case .application: "App"
        case .file: "File"
        case .folder: "Folder"
        case .website: "Website"
        case .note: "Note"
        case .terminalProfile: "Terminal"
        case .shortcut: "Shortcut"
        }
    }
    var symbol: String {
        switch self {
        case .application: "app.fill"
        case .file: "doc.fill"
        case .folder: "folder.fill"
        case .website: "globe"
        case .note: "note.text"
        case .terminalProfile: "terminal.fill"
        case .shortcut: "bolt.fill"
        }
    }
}

enum SessionSource: String, Codable {
    case scheduled, free
}

enum Weekday: String, Codable, CaseIterable, Identifiable, Comparable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday

    var id: String { rawValue }

    var index: Int {
        switch self {
        case .monday: 0
        case .tuesday: 1
        case .wednesday: 2
        case .thursday: 3
        case .friday: 4
        case .saturday: 5
        case .sunday: 6
        }
    }

    var shortLabel: String {
        switch self {
        case .monday: "Mon"
        case .tuesday: "Tue"
        case .wednesday: "Wed"
        case .thursday: "Thu"
        case .friday: "Fri"
        case .saturday: "Sat"
        case .sunday: "Sun"
        }
    }

    var tinyLabel: String {
        switch self {
        case .monday: "M"
        case .tuesday: "T"
        case .wednesday: "W"
        case .thursday: "T"
        case .friday: "F"
        case .saturday: "S"
        case .sunday: "S"
        }
    }

    var fullLabel: String { rawValue.capitalized }

    static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.index < rhs.index }

    static func from(index: Int) -> Weekday? {
        allCases.first { $0.index == index }
    }

    static var today: Weekday {
        from(index: Week.todayIndex) ?? .monday
    }
}

enum TaskSource: String, Codable, CaseIterable {
    case manual, todoist
}

enum WeekTemplateKind: String, Codable, CaseIterable, Identifiable {
    case routine, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .routine: "Routine week"
        case .custom: "Custom week"
        }
    }
}

@Model final class Resource {
    var id = UUID()
    var typeRaw: String
    var name: String
    var path: String?
    var url: String?
    var applicationIdentifier: String?
    var securityScopedBookmark: Data?
    var notes: String?
    var sortOrder: Int
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var workspace: Workspace?
    var type: ResourceType {
        get { ResourceType(rawValue: typeRaw) ?? .note }
        set { typeRaw = newValue.rawValue }
    }
    init(type: ResourceType, name: String, path: String? = nil, url: String? = nil,
         bundleID: String? = nil, notes: String? = nil, sortOrder: Int = 0) {
        self.typeRaw = type.rawValue; self.name = name; self.path = path; self.url = url
        self.applicationIdentifier = bundleID; self.notes = notes; self.sortOrder = sortOrder
    }
}

@Model final class Workspace {
    var id = UUID()
    var name: String
    var summary: String?
    @Relationship(deleteRule: .cascade, inverse: \Resource.workspace) var resources: [Resource] = []
    var createdAt = Date()
    var updatedAt = Date()
    init(name: String, summary: String? = nil) { self.name = name; self.summary = summary }
}

/// Legacy task model retained for lightweight migration from older stores.
@Model final class TaskItem {
    var id = UUID()
    var title: String
    var isCompleted = false
    var completedAt: Date?
    var createdAt = Date()
    var plannedDay: Int?   // 0 = Monday ... 6 = Sunday, nil = unscheduled
    var activity: Activity?
    init(_ title: String, done: Bool = false) {
        self.title = title; self.isCompleted = done
        if done { completedAt = .now }
    }
}

@Model final class Activity {
    var id = UUID()
    var title: String
    var summary: String?
    var category: String?
    var icon: String?
    var accentHex: String?
    var weeklyObjective: String?
    var statusRaw = ActivityStatus.planned.rawValue
    var timerMinutes: Int = 25
    var autoStartTimer = false
    var isPinned = false
    var lastOpenedAt: Date?
    var weekStart: Date          // retained for legacy schema compatibility
    var workspace: Workspace?
    @Relationship(deleteRule: .cascade, inverse: \TaskItem.activity) var tasks: [TaskItem] = []
    @Relationship(deleteRule: .nullify, inverse: \WeeklyActivity.activity) var weeklyConnections: [WeeklyActivity] = []
    @Relationship(deleteRule: .nullify, inverse: \ActivitySession.activity) var sessions: [ActivitySession] = []
    var createdAt = Date()
    var updatedAt = Date()

    var status: ActivityStatus {
        get { ActivityStatus(rawValue: statusRaw) ?? .planned }
        set { statusRaw = newValue.rawValue }
    }

    /// Derived progress from the current weekly connection if present, falling back to legacy tasks.
    var progress: Double {
        if let conn = currentWeekConnection {
            return conn.progress
        }
        if status == .completed { return 1 }
        guard !tasks.isEmpty else { return 0 }
        return Double(tasks.filter(\.isCompleted).count) / Double(tasks.count)
    }

    var currentWeekConnection: WeeklyActivity? {
        weeklyConnections.first { conn in
            guard let plan = conn.weeklyPlan else { return false }
            return Week.isSameWeek(plan.weekStart, Week.start)
        }
    }

    func connection(in plan: WeeklyPlan) -> WeeklyActivity? {
        weeklyConnections.first { $0.weeklyPlan?.id == plan.id }
    }

    init(title: String, category: String?, icon: String, accentHex: String,
         objective: String?, weekStart: Date = Week.start) {
        self.title = title; self.category = category; self.icon = icon
        self.accentHex = accentHex; self.weeklyObjective = objective; self.weekStart = weekStart
    }
}

// MARK: - Weekly Planning Models

@Model final class WeeklyPlan {
    var id = UUID()
    var weekStart: Date
    var weekEnd: Date
    var templateID: UUID?
    @Relationship(deleteRule: .cascade, inverse: \WeeklyActivity.weeklyPlan) var connections: [WeeklyActivity] = []
    var createdAt = Date()
    var updatedAt = Date()

    var weekNumber: Int { Week.weekNumber(for: weekStart) }
    var dateRangeLabel: String { Week.dateRange(for: weekStart) }
    var isCurrentWeek: Bool { Week.isSameWeek(weekStart, Week.start) }

    var sortedConnections: [WeeklyActivity] {
        connections.sorted { ($0.activity?.title ?? "") < ($1.activity?.title ?? "") }
    }

    var totalTaskCount: Int {
        connections.reduce(0) { $0 + $1.tasks.count }
    }

    var completedTaskCount: Int {
        connections.reduce(0) { $0 + $1.completedTaskCount }
    }

    var progress: Double {
        guard !connections.isEmpty else { return 0 }
        let total = totalTaskCount
        if total > 0 {
            return Double(completedTaskCount) / Double(total)
        }
        return connections.map(\.progress).reduce(0, +) / Double(connections.count)
    }

    func connections(on day: Weekday) -> [WeeklyActivity] {
        sortedConnections.filter { $0.selectedDaysSet.contains(day) }
    }

    init(weekStart: Date, templateID: UUID? = nil) {
        let normalized = Week.start(of: weekStart)
        self.weekStart = normalized
        self.weekEnd = Week.end(of: normalized)
        self.templateID = templateID
    }
}

@Model final class WeeklyActivity {
    var id = UUID()
    var weeklyPlan: WeeklyPlan?
    var activity: Activity?
    var selectedDaysRaw: [String] = []
    var notes: String?
    var canvasX: Double?
    var canvasY: Double?
    @Relationship(deleteRule: .cascade, inverse: \WeeklyTask.weeklyActivity) var tasks: [WeeklyTask] = []
    var createdAt = Date()
    var updatedAt = Date()

    var selectedDays: [Weekday] {
        get {
            Array(Set(selectedDaysRaw.compactMap(Weekday.init(rawValue:)))).sorted()
        }
        set {
            selectedDaysRaw = Array(Set(newValue)).sorted().map(\.rawValue)
            updatedAt = .now
        }
    }

    var selectedDaysSet: Set<Weekday> {
        Set(selectedDaysRaw.compactMap(Weekday.init(rawValue:)))
    }

    var sortedTasks: [WeeklyTask] {
        tasks.sorted { $0.createdAt < $1.createdAt }
    }

    var completedTaskCount: Int {
        tasks.filter(\.completed).count
    }

    var progress: Double {
        guard !tasks.isEmpty else { return 0 }
        return Double(completedTaskCount) / Double(tasks.count)
    }

    var status: ActivityStatus {
        guard !tasks.isEmpty else { return .planned }
        if completedTaskCount == tasks.count { return .completed }
        if completedTaskCount > 0 { return .inProgress }
        return .planned
    }

    init(weeklyPlan: WeeklyPlan? = nil, activity: Activity? = nil, selectedDays: [Weekday] = [], notes: String? = nil) {
        self.weeklyPlan = weeklyPlan
        self.activity = activity
        self.selectedDaysRaw = Array(Set(selectedDays)).sorted().map(\.rawValue)
        self.notes = notes
    }
}

@Model final class WeeklyTask {
    var id = UUID()
    var title: String
    var completed = false
    var completedAt: Date?
    var sourceRaw: String = TaskSource.manual.rawValue
    var externalID: String?
    var monthlyObjectiveID: UUID?
    var weeklyActivity: WeeklyActivity?
    var createdAt = Date()
    var updatedAt = Date()

    var source: TaskSource {
        get { TaskSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    func setCompleted(_ value: Bool) {
        completed = value
        completedAt = value ? .now : nil
        updatedAt = .now
        weeklyActivity?.updatedAt = .now
        weeklyActivity?.weeklyPlan?.updatedAt = .now
    }

    init(title: String, completed: Bool = false, source: TaskSource = .manual, externalID: String? = nil) {
        self.title = title
        self.completed = completed
        self.completedAt = completed ? .now : nil
        self.sourceRaw = source.rawValue
        self.externalID = externalID
    }
}

@Model final class WeekTemplate {
    var id = UUID()
    var name: String
    var templateDescription: String?
    var kindRaw: String = WeekTemplateKind.routine.rawValue
    @Relationship(deleteRule: .cascade, inverse: \TemplateActivity.template) var connections: [TemplateActivity] = []
    var createdAt = Date()
    var updatedAt = Date()

    var kind: WeekTemplateKind {
        get { WeekTemplateKind(rawValue: kindRaw) ?? .routine }
        set { kindRaw = newValue.rawValue }
    }

    init(name: String, description: String? = nil, kind: WeekTemplateKind = .routine) {
        self.name = name
        self.templateDescription = description
        self.kindRaw = kind.rawValue
    }
}

@Model final class TemplateActivity {
    var id = UUID()
    var activityID: UUID
    var selectedDaysRaw: [String] = []
    var defaultTaskTitles: [String] = []
    var notes: String?
    var template: WeekTemplate?

    var selectedDays: [Weekday] {
        get { Array(Set(selectedDaysRaw.compactMap(Weekday.init(rawValue:)))).sorted() }
        set { selectedDaysRaw = Array(Set(newValue)).sorted().map(\.rawValue) }
    }

    init(activityID: UUID, selectedDays: [Weekday], defaultTaskTitles: [String], notes: String? = nil) {
        self.activityID = activityID
        self.selectedDaysRaw = Array(Set(selectedDays)).sorted().map(\.rawValue)
        self.defaultTaskTitles = defaultTaskTitles
        self.notes = notes
    }
}

@Model final class ActivitySession {
    var id = UUID()
    var activity: Activity?
    var startedAt: Date
    var endedAt: Date?
    var sourceRaw: String = SessionSource.free.rawValue
    var weeklyActivityID: UUID?

    var source: SessionSource {
        get { SessionSource(rawValue: sourceRaw) ?? .free }
        set { sourceRaw = newValue.rawValue }
    }

    var durationSeconds: TimeInterval {
        (endedAt ?? .now).timeIntervalSince(startedAt)
    }

    init(activity: Activity?, source: SessionSource, weeklyActivityID: UUID? = nil, startedAt: Date = .now) {
        self.activity = activity
        self.sourceRaw = source.rawValue
        self.weeklyActivityID = weeklyActivityID
        self.startedAt = startedAt
    }
}

enum AvatarKind: String, Codable, CaseIterable, Identifiable {
    case initials
    case abstract
    case image

    var id: String { rawValue }
}

@Model final class UserProfile {
    var id = UUID()
    var name: String
    var username: String
    var avatarKindRaw: String = AvatarKind.initials.rawValue
    var avatarPreset: String?
    var avatarFilename: String?
    var createdAt = Date()
    var updatedAt = Date()

    var avatarKind: AvatarKind {
        get { AvatarKind(rawValue: avatarKindRaw) ?? .initials }
        set { avatarKindRaw = newValue.rawValue }
    }

    var initials: String {
        let parts = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "FD" : letters.uppercased()
    }

    init(
        name: String,
        username: String,
        avatarKind: AvatarKind = .initials,
        avatarPreset: String? = nil,
        avatarFilename: String? = nil
    ) {
        self.name = name
        self.username = username
        self.avatarKindRaw = avatarKind.rawValue
        self.avatarPreset = avatarPreset
        self.avatarFilename = avatarFilename
    }
}

// MARK: - Monthly Planning Models

enum ObjectiveStatus: String, Codable, CaseIterable, Identifiable {
    case notStarted = "not_started"
    case inProgress = "in_progress"
    case completed = "completed"
    case paused = "paused"
    case cancelled = "cancelled"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .notStarted: "Not started"
        case .inProgress: "In progress"
        case .completed: "Completed"
        case .paused: "Paused"
        case .cancelled: "Cancelled"
        }
    }

    var symbol: String {
        switch self {
        case .notStarted: "circle"
        case .inProgress: "circle.lefthalf.filled"
        case .completed: "checkmark.circle.fill"
        case .paused: "pause.circle.fill"
        case .cancelled: "xmark.circle.fill"
        }
    }
}

enum ObjectivePriority: String, Codable, CaseIterable, Identifiable {
    case low, medium, high

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

@Model final class MonthlyPlan {
    var id = UUID()
    var year: Int
    var month: Int // 1...12
    var intention: String?
    @Relationship(deleteRule: .cascade, inverse: \MonthlyObjective.monthlyPlan) var objectives: [MonthlyObjective] = []
    @Relationship(deleteRule: .cascade, inverse: \MonthlyEvent.monthlyPlan) var events: [MonthlyEvent] = []
    var createdAt = Date()
    var updatedAt = Date()

    var sortedObjectives: [MonthlyObjective] {
        objectives.sorted {
            if $0.displayOrder != $1.displayOrder { return $0.displayOrder < $1.displayOrder }
            return $0.createdAt < $1.createdAt
        }
    }

    var sortedEvents: [MonthlyEvent] {
        events.sorted { $0.date < $1.date }
    }

    init(year: Int, month: Int, intention: String? = nil) {
        self.year = year
        self.month = month
        self.intention = intention
    }
}

@Model final class MonthlyObjective {
    var id = UUID()
    var monthlyPlan: MonthlyPlan?
    var title: String
    var objectiveDescription: String?
    var statusRaw: String = ObjectiveStatus.notStarted.rawValue
    var priorityRaw: String?
    var targetDate: Date?
    var activityID: UUID?
    var displayOrder: Int = 0
    var createdAt = Date()
    var updatedAt = Date()

    var status: ObjectiveStatus {
        get { ObjectiveStatus(rawValue: statusRaw) ?? .notStarted }
        set {
            statusRaw = newValue.rawValue
            updatedAt = .now
        }
    }

    var priority: ObjectivePriority? {
        get { priorityRaw.flatMap(ObjectivePriority.init(rawValue:)) }
        set {
            priorityRaw = newValue?.rawValue
            updatedAt = .now
        }
    }

    init(
        monthlyPlan: MonthlyPlan? = nil,
        title: String,
        description: String? = nil,
        status: ObjectiveStatus = .notStarted,
        priority: ObjectivePriority? = nil,
        targetDate: Date? = nil,
        activityID: UUID? = nil,
        displayOrder: Int = 0
    ) {
        self.monthlyPlan = monthlyPlan
        self.title = title
        self.objectiveDescription = description
        self.statusRaw = status.rawValue
        self.priorityRaw = priority?.rawValue
        self.targetDate = targetDate
        self.activityID = activityID
        self.displayOrder = displayOrder
    }
}

@Model final class MonthlyEvent {
    var id = UUID()
    var monthlyPlan: MonthlyPlan?
    var title: String
    var eventDescription: String?
    var date: Date
    var startTime: Date?
    var endTime: Date?
    var isAllDay: Bool = true
    var colorHex: String? = "#FBBF24"
    var createdAt = Date()
    var updatedAt = Date()

    init(
        monthlyPlan: MonthlyPlan? = nil,
        title: String,
        description: String? = nil,
        date: Date,
        startTime: Date? = nil,
        endTime: Date? = nil,
        isAllDay: Bool = true,
        colorHex: String? = "#FBBF24"
    ) {
        self.monthlyPlan = monthlyPlan
        self.title = title
        self.eventDescription = description
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.isAllDay = isAllDay
        self.colorHex = colorHex
    }
}

@Model final class MonthlyReview {
    var id = UUID()
    var year: Int
    var month: Int
    var generatedAt = Date()
    var accomplishments: String?
    var challenges: String?
    var carryForward: String?
    var snapshotData: Data?
    var version: Int = 1

    init(
        year: Int,
        month: Int,
        accomplishments: String? = nil,
        challenges: String? = nil,
        carryForward: String? = nil,
        snapshotData: Data? = nil,
        version: Int = 1
    ) {
        self.year = year
        self.month = month
        self.accomplishments = accomplishments
        self.challenges = challenges
        self.carryForward = carryForward
        self.snapshotData = snapshotData
        self.version = version
    }
}

// MARK: - Week Utilities

enum Week {
    static let weekStartKey = "weekStartWeekday" // 2 = Monday (default), 1 = Sunday

    static var firstWeekday: Int {
        let stored = UserDefaults.standard.integer(forKey: weekStartKey)
        return (1...7).contains(stored) ? stored : 2
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.firstWeekday = firstWeekday
        c.minimumDaysInFirstWeek = 4
        return c
    }

    static var start: Date { start(of: .now) }

    static func start(of date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func end(of weekStart: Date) -> Date {
        let s = start(of: weekStart)
        return calendar.date(byAdding: .day, value: 6, to: s) ?? s
    }

    static func shift(_ weekStart: Date, byWeeks delta: Int) -> Date {
        let s = start(of: weekStart)
        return calendar.date(byAdding: .weekOfYear, value: delta, to: s) ?? s
    }

    static func isSameWeek(_ a: Date, _ b: Date) -> Bool {
        calendar.isDate(start(of: a), equalTo: start(of: b), toGranularity: .day)
    }

    static func weekNumber(for date: Date) -> Int {
        calendar.component(.weekOfYear, from: start(of: date))
    }

    static func yearForWeek(for date: Date) -> Int {
        calendar.component(.yearForWeekOfYear, from: start(of: date))
    }

    static func dateRange(for weekStart: Date) -> String {
        let s = start(of: weekStart)
        let e = end(of: s)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: s)) – \(formatter.string(from: e))"
    }

    static let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    static var todayIndex: Int {
        (calendar.component(.weekday, from: .now) + 5) % 7
    }

    @MainActor static func findPlan(for weekStart: Date, in ctx: ModelContext) -> WeeklyPlan? {
        let plans = (try? ctx.fetch(FetchDescriptor<WeeklyPlan>())) ?? []
        return plans.first { isSameWeek($0.weekStart, weekStart) }
    }

    @MainActor static func ensurePlan(for weekStart: Date, in ctx: ModelContext) -> WeeklyPlan {
        if let existing = findPlan(for: weekStart, in: ctx) { return existing }
        let plan = WeeklyPlan(weekStart: weekStart)
        ctx.insert(plan)
        try? ctx.save()
        return plan
    }

    /// Creates independent copies of a template's connections into the target plan.
    @MainActor static func apply(template: WeekTemplate, to plan: WeeklyPlan, replaceExisting: Bool, in ctx: ModelContext) {
        if replaceExisting {
            for existing in Array(plan.connections) {
                ctx.delete(existing)
            }
            plan.connections = []
        }

        let activities = (try? ctx.fetch(FetchDescriptor<Activity>())) ?? []
        let byID = Dictionary(uniqueKeysWithValues: activities.map { ($0.id, $0) })
        let existingActivityIDs = Set(plan.connections.compactMap { $0.activity?.id })

        for tc in template.connections {
            guard let activity = byID[tc.activityID] else { continue }
            if !replaceExisting && existingActivityIDs.contains(activity.id) { continue }
            let conn = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: tc.selectedDays, notes: tc.notes)
            ctx.insert(conn)
            for title in tc.defaultTaskTitles {
                let task = WeeklyTask(title: title)
                task.weeklyActivity = conn
                ctx.insert(task)
            }
            plan.connections.append(conn)
        }
        plan.templateID = template.id
        plan.updatedAt = .now
        try? ctx.save()
    }
}

extension TaskItem {
    func setDone(_ v: Bool) {
        isCompleted = v; completedAt = v ? .now : nil
        guard let a = activity else { return }
        a.status = a.progress >= 1 ? .completed : (a.progress > 0 ? .inProgress : .planned)
    }
}
