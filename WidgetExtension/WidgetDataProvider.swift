import WidgetKit
import AppIntents
import FocusDeckShared

struct FocusDeckWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let isStale: Bool
}

struct WidgetDataProvider: TimelineProvider {
    func placeholder(in context: Context) -> FocusDeckWidgetEntry {
        FocusDeckWidgetEntry(date: .now, snapshot: .placeholder, isStale: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusDeckWidgetEntry) -> Void) {
        let now = Date()
        let loaded = WidgetSnapshotStore.load()
        let fallback: WidgetSnapshot = context.isPreview ? .placeholder : .empty(for: now)
        let entry = FocusDeckWidgetEntry(
            date: now,
            snapshot: (loaded ?? fallback).adjusted(for: now),
            isStale: isStale(loaded, relativeTo: now)
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusDeckWidgetEntry>) -> Void) {
        let now = Date()
        let loaded = WidgetSnapshotStore.load()
        let entry = FocusDeckWidgetEntry(
            date: now,
            snapshot: (loaded ?? .empty(for: now)).adjusted(for: now),
            isStale: isStale(loaded, relativeTo: now)
        )
        // Respect WidgetKit budgets: refresh every 30 minutes (or sooner at midnight).
        // The main app also pushes reloads on meaningful changes.
        let in30Min = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        let tomorrow = Calendar.current.startOfDay(for: now).addingTimeInterval(86400 + 60)
        let nextRefresh = min(in30Min, tomorrow)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func isStale(_ snapshot: WidgetSnapshot?, relativeTo now: Date) -> Bool {
        guard let snapshot else { return false }
        return now.timeIntervalSince(snapshot.generatedAt) > 60 * 60 * 12
    }
}

/// Interactive widget intent (macOS 14+) that toggles a shared weekly task in the App Group cache
/// and queues reconciliation for the main FocusDeck app's SwiftData store.
struct ToggleWeeklyTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Weekly Task"
    static var description = IntentDescription("Marks a shared weekly task complete or incomplete.")

    @Parameter(title: "Task ID")
    var taskID: String

    init() {}

    init(taskID: String) {
        self.taskID = taskID
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: taskID) {
            _ = WidgetSnapshotStore.queueTaskToggle(taskID: id)
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}
