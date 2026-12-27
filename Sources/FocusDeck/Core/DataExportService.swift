import AppKit
import Foundation
import SwiftData
import UniformTypeIdentifiers

struct FocusDeckBackup: Codable {
    struct ProfileDTO: Codable {
        var id: UUID
        var name: String
        var username: String
        var avatarKind: String
        var avatarPreset: String?
        var createdAt: Date
        var updatedAt: Date
    }

    struct ResourceDTO: Codable {
        var id: UUID
        var type: String
        var name: String
        var path: String?
        var url: String?
        var bundleID: String?
        var notes: String?
        var sortOrder: Int
    }

    struct ActivityDTO: Codable {
        var id: UUID
        var title: String
        var category: String?
        var icon: String?
        var accentHex: String?
        var objective: String?
        var timerMinutes: Int
        var autoStartTimer: Bool
        var isPinned: Bool
        var workspaceName: String?
        var resources: [ResourceDTO]
    }

    struct WeeklyTaskDTO: Codable {
        var id: UUID
        var title: String
        var completed: Bool
        var completedAt: Date?
    }

    struct WeeklyActivityDTO: Codable {
        var id: UUID
        var activityTitle: String?
        var selectedDays: [String]
        var notes: String?
        var tasks: [WeeklyTaskDTO]
    }

    struct WeeklyPlanDTO: Codable {
        var id: UUID
        var weekStart: Date
        var weekEnd: Date
        var connections: [WeeklyActivityDTO]
    }

    struct SessionDTO: Codable {
        var id: UUID
        var activityTitle: String?
        var startedAt: Date
        var endedAt: Date?
        var source: String
    }

    var exportedAt: Date
    var appVersion: String
    var profiles: [ProfileDTO]
    var activities: [ActivityDTO]
    var plans: [WeeklyPlanDTO]
    var sessions: [SessionDTO]
}

@MainActor enum DataExportService {
    static func exportBackup(from ctx: ModelContext) -> String? {
        let profiles = (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []
        let activities = (try? ctx.fetch(FetchDescriptor<Activity>())) ?? []
        let plans = (try? ctx.fetch(FetchDescriptor<WeeklyPlan>())) ?? []
        let sessions = (try? ctx.fetch(FetchDescriptor<ActivitySession>())) ?? []

        let backup = FocusDeckBackup(
            exportedAt: .now,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            profiles: profiles.map {
                .init(id: $0.id, name: $0.name, username: $0.username,
                      avatarKind: $0.avatarKindRaw, avatarPreset: $0.avatarPreset,
                      createdAt: $0.createdAt, updatedAt: $0.updatedAt)
            },
            activities: activities.map { a in
                .init(
                    id: a.id, title: a.title, category: a.category, icon: a.icon,
                    accentHex: a.accentHex, objective: a.weeklyObjective,
                    timerMinutes: a.timerMinutes, autoStartTimer: a.autoStartTimer,
                    isPinned: a.isPinned, workspaceName: a.workspace?.name,
                    resources: (a.workspace?.resources ?? []).sorted { $0.sortOrder < $1.sortOrder }.map {
                        .init(id: $0.id, type: $0.typeRaw, name: $0.name, path: $0.path,
                              url: $0.url, bundleID: $0.applicationIdentifier,
                              notes: $0.notes, sortOrder: $0.sortOrder)
                    }
                )
            },
            plans: plans.map { p in
                .init(
                    id: p.id, weekStart: p.weekStart, weekEnd: p.weekEnd,
                    connections: p.sortedConnections.map { c in
                        .init(
                            id: c.id, activityTitle: c.activity?.title,
                            selectedDays: c.selectedDaysRaw, notes: c.notes,
                            tasks: c.sortedTasks.map {
                                .init(id: $0.id, title: $0.title, completed: $0.completed, completedAt: $0.completedAt)
                            }
                        )
                    }
                )
            },
            sessions: sessions.map {
                .init(id: $0.id, activityTitle: $0.activity?.title,
                      startedAt: $0.startedAt, endedAt: $0.endedAt, source: $0.sourceRaw)
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(backup) else { return "Failed to encode backup JSON." }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "FocusDeck-Backup-\(formatter.string(from: .now)).json"

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return nil
        } catch {
            return "Export failed: \(error.localizedDescription)"
        }
    }

    /// Safely deletes all local SwiftData records and clears the App Group snapshot.
    static func resetAllData(in ctx: ModelContext, includeProfile: Bool) {
        for item in (try? ctx.fetch(FetchDescriptor<ActivitySession>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<WeeklyTask>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<WeeklyActivity>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<WeeklyPlan>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<TemplateActivity>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<WeekTemplate>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<TaskItem>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<Resource>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<Workspace>())) ?? [] { ctx.delete(item) }
        for item in (try? ctx.fetch(FetchDescriptor<Activity>())) ?? [] { ctx.delete(item) }
        if includeProfile {
            for profile in (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? [] {
                AvatarStorage.deleteImage(filename: profile.avatarFilename)
                ctx.delete(profile)
            }
        }
        try? ctx.save()
        WidgetSyncService.sync(in: ctx, forceReload: true)
    }
}
