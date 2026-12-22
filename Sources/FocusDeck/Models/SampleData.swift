import SwiftData
import Foundation

enum SampleData {
    @MainActor static func seedIfNeeded(_ ctx: ModelContext) {
        let activityCount = (try? ctx.fetchCount(FetchDescriptor<Activity>())) ?? 0
        let planCount = (try? ctx.fetchCount(FetchDescriptor<WeeklyPlan>())) ?? 0

        if activityCount == 0 {
            seedFreshInstall(ctx)
        } else if planCount == 0 {
            migrateExistingActivitiesToCurrentPlan(ctx)
        }
    }

    @MainActor private static func seedFreshInstall(_ ctx: ModelContext) {
        let w = Week.start

        let courtyaWS = Workspace(name: "Courtya Dev", summary: "Insurance platform")
        courtyaWS.resources = [
            Resource(type: .application, name: "IntelliJ IDEA", bundleID: "com.jetbrains.intellij", sortOrder: 0),
            Resource(type: .terminalProfile, name: "Backend terminal", path: "~/Developer/courtya-backend", sortOrder: 1),
            Resource(type: .folder, name: "Frontend repo", path: "~/Developer/courtya-frontend", sortOrder: 2),
            Resource(type: .website, name: "Project docs", url: "https://github.com", sortOrder: 3),
        ]
        let dsWS = Workspace(name: "Machine Learning Study")
        dsWS.resources = [
            Resource(type: .application, name: "PyCharm", bundleID: "com.jetbrains.pycharm", sortOrder: 0),
            Resource(type: .folder, name: "Datasets", path: "~/Datasets", sortOrder: 1),
            Resource(type: .website, name: "Kaggle: Intro to ML",
                     url: "https://www.kaggle.com/learn/intro-to-machine-learning/course", sortOrder: 2),
        ]
        let blWS = Workspace(name: "Blender Practice")
        blWS.resources = [
            Resource(type: .application, name: "Blender", bundleID: "org.blenderfoundation.blender", sortOrder: 0),
            Resource(type: .note, name: "Model one small prop; keep it under 2k tris", sortOrder: 1),
        ]

        let a1 = Activity(title: "Courtya", category: "Software Development", icon: "hammer.fill",
                          accentHex: "#A78BFA", objective: "Make progress on the insurance management platform.", weekStart: w)
        a1.workspace = courtyaWS

        let a2 = Activity(title: "Data Science", category: "Learning", icon: "chart.xyaxis.line",
                          accentHex: "#22D3EE", objective: "Continue ML learning and finish practical exercises.", weekStart: w)
        a2.workspace = dsWS

        let a3 = Activity(title: "Blender", category: "Creative Learning", icon: "cube.fill",
                          accentHex: "#F472B6", objective: "Practice 3D modeling with one small exercise.", weekStart: w)
        a3.workspace = blWS

        [courtyaWS, dsWS, blWS].forEach(ctx.insert)
        [a1, a2, a3].forEach(ctx.insert)

        // Create current weekly plan with shared activity-week connections.
        let plan = WeeklyPlan(weekStart: w)
        ctx.insert(plan)

        let c1 = WeeklyActivity(weeklyPlan: plan, activity: a1,
                                selectedDays: [.monday, .wednesday, .friday],
                                notes: "Focus on API readiness and auth hardening.")
        let c1Tasks = [
            WeeklyTask(title: "Implement authentication improvements", completed: false),
            WeeklyTask(title: "Finish the dashboard API", completed: true),
        ]
        for t in c1Tasks { t.weeklyActivity = c1; ctx.insert(t) }
        c1.tasks = c1Tasks
        ctx.insert(c1)

        let c2 = WeeklyActivity(weeklyPlan: plan, activity: a2,
                                selectedDays: [.tuesday, .thursday, .saturday],
                                notes: "Work through exercises slowly and document metrics.")
        let c2Tasks = [
            WeeklyTask(title: "Complete the machine learning lesson"),
            WeeklyTask(title: "Build a small classification model"),
        ]
        for t in c2Tasks { t.weeklyActivity = c2; ctx.insert(t) }
        c2.tasks = c2Tasks
        ctx.insert(c2)

        let c3 = WeeklyActivity(weeklyPlan: plan, activity: a3,
                                selectedDays: [.sunday],
                                notes: "Keep the prop under 2k tris.")
        let c3Tasks = [
            WeeklyTask(title: "Complete the mug modeling exercise"),
        ]
        for t in c3Tasks { t.weeklyActivity = c3; ctx.insert(t) }
        c3.tasks = c3Tasks
        ctx.insert(c3)

        plan.connections = [c1, c2, c3]

        // Create a starter reusable routine template matching this week.
        let routine = WeekTemplate(name: "Balanced Routine", description: "Standard weekly cadence across engineering, ML, and 3D practice.", kind: .routine)
        ctx.insert(routine)

        let tc1 = TemplateActivity(activityID: a1.id, selectedDays: c1.selectedDays,
                                   defaultTaskTitles: c1Tasks.map(\.title), notes: c1.notes)
        let tc2 = TemplateActivity(activityID: a2.id, selectedDays: c2.selectedDays,
                                   defaultTaskTitles: c2Tasks.map(\.title), notes: c2.notes)
        let tc3 = TemplateActivity(activityID: a3.id, selectedDays: c3.selectedDays,
                                   defaultTaskTitles: c3Tasks.map(\.title), notes: c3.notes)
        for tc in [tc1, tc2, tc3] {
            tc.template = routine
            ctx.insert(tc)
        }
        routine.connections = [tc1, tc2, tc3]
        plan.templateID = routine.id

        try? ctx.save()
    }

    @MainActor private static func migrateExistingActivitiesToCurrentPlan(_ ctx: ModelContext) {
        let activities = (try? ctx.fetch(FetchDescriptor<Activity>())) ?? []
        guard !activities.isEmpty else { return }

        let plan = WeeklyPlan(weekStart: Week.start)
        ctx.insert(plan)

        for a in activities {
            let inferredDays = Set(a.tasks.compactMap { $0.plannedDay.flatMap(Weekday.from(index:)) })
            let days = inferredDays.isEmpty ? [.monday, .wednesday, .friday] : Array(inferredDays).sorted()
            let conn = WeeklyActivity(weeklyPlan: plan, activity: a, selectedDays: days, notes: a.weeklyObjective)
            ctx.insert(conn)

            for oldTask in a.tasks.sorted(by: { $0.createdAt < $1.createdAt }) {
                let wt = WeeklyTask(title: oldTask.title, completed: oldTask.isCompleted)
                wt.completedAt = oldTask.completedAt
                wt.createdAt = oldTask.createdAt
                wt.weeklyActivity = conn
                ctx.insert(wt)
            }
            plan.connections.append(conn)
        }

        try? ctx.save()
    }
}
