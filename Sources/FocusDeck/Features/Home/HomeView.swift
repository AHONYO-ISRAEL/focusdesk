import SwiftUI
import SwiftData

/// Visual-first Home screen combining an animated floating Activity Constellation
/// with a compact daily command center (header, weekly strip, and ~310px daily panel).
struct HomeView: View {
    enum OverviewScope: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "Week"
        var id: String { rawValue }
    }

    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Query(sort: \MonthlyPlan.year, order: .reverse) private var monthlyPlans: [MonthlyPlan]
    @Query(sort: \WeeklyTask.createdAt) private var allWeeklyTasks: [WeeklyTask]
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @Environment(\.modelContext) private var ctx

    var onSelect: (Activity) -> Void
    var onOpenMonthPlanning: () -> Void = {}
    var onQuickCapture: () -> Void
    var onOpenCommandPalette: () -> Void
    var onOpenSettings: () -> Void

    @State private var viewedWeekStart: Date = Week.start
    @State private var selectedDay: Weekday = Weekday.today
    @State private var overviewScope: OverviewScope = .today
    @State private var creating = false
    @State private var editing: Activity?
    @State private var configuring: WeeklyActivity?
    @State private var showFreeLauncher = false
    @State private var toast: String?

    private var activePlan: WeeklyPlan? {
        plans.first { Week.isSameWeek($0.weekStart, viewedWeekStart) }
    }

    private var weekConnections: [WeeklyActivity] {
        activePlan?.sortedConnections ?? []
    }

    private var panelConnections: [WeeklyActivity] {
        let base: [WeeklyActivity] = overviewScope == .week
            ? (activePlan?.sortedConnections ?? [])
            : (activePlan?.connections(on: selectedDay) ?? [])

        return base.sorted { lhs, rhs in
            let lPin = lhs.activity?.isPinned ?? false
            let rPin = rhs.activity?.isPinned ?? false
            if lPin != rPin { return lPin }

            let lIncomplete = lhs.tasks.contains { !$0.completed }
            let rIncomplete = rhs.tasks.contains { !$0.completed }
            if lIncomplete != rIncomplete { return lIncomplete }

            let lDate = lhs.activity?.lastOpenedAt ?? .distantPast
            let rDate = rhs.activity?.lastOpenedAt ?? .distantPast
            if lDate != rDate { return lDate > rDate }

            return (lhs.activity?.title ?? "") < (rhs.activity?.title ?? "")
        }
    }

    private var panelTitle: String {
        if overviewScope == .week {
            return "Week \(Week.weekNumber(for: viewedWeekStart))"
        }
        if Week.isSameWeek(viewedWeekStart, Week.start) && selectedDay == Weekday.today {
            return "Today · \(selectedDay.fullLabel)"
        }
        return selectedDay.fullLabel
    }

    var body: some View {
        VStack(spacing: 12) {
            compactHeader
            WeeklyStripView(
                viewedWeekStart: $viewedWeekStart,
                selectedDay: $selectedDay,
                scope: $overviewScope,
                plan: activePlan
            )

            HStack(spacing: 14) {
                ActivityConstellationView(
                    weekNumber: Week.weekNumber(for: viewedWeekStart),
                    connections: weekConnections,
                    overallProgress: activePlan?.progress ?? 0,
                    onOpenActivity: { onSelect($0) },
                    onLaunchActivity: { activity, conn in
                        launch(activity, source: .scheduled, weeklyActivityID: conn.id, trackSession: true)
                    },
                    onEditActivity: { editing = $0 },
                    onConfigureConnection: { configuring = $0 },
                    onAddActivity: { creating = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(spacing: 12) {
                    MonthlyOverviewCard(
                        snapshot: MonthlyOverviewProvider.snapshot(
                            for: MonthKey.current(),
                            plans: monthlyPlans,
                            weeklyPlans: plans,
                            tasks: allWeeklyTasks
                        ),
                        onOpenMonth: onOpenMonthPlanning,
                        onCreatePlan: {
                            _ = MonthlyPlanningService.createPlan(for: MonthKey.current(), in: ctx)
                            onOpenMonthPlanning()
                        }
                    )

                    DailyActivityPanel(
                        title: panelTitle,
                        connections: panelConnections,
                        onToggleTask: { task in
                            withAnimation(Theme.spring) {
                                task.setCompleted(!task.completed)
                                try? ctx.save()
                            }
                        },
                        onOpenActivity: { onSelect($0) },
                        onLaunchActivity: { activity, conn in
                            launch(activity, source: .scheduled, weeklyActivityID: conn.id, trackSession: true)
                        },
                        onConfigureConnection: { configuring = $0 },
                        onStartSomethingElse: { showFreeLauncher = true }
                    )
                }
                .frame(width: 310)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.callout)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $creating) {
            ActivityEditor(activity: nil) { newActivity in
                let plan = activePlan ?? Week.ensurePlan(for: viewedWeekStart, in: ctx)
                let conn = WeeklyActivity(weeklyPlan: plan, activity: newActivity, selectedDays: [selectedDay])
                ctx.insert(conn)
                plan.connections.append(conn)
                plan.updatedAt = .now
                try? ctx.save()
                configuring = conn
            }
        }
        .sheet(item: $editing) { ActivityEditor(activity: $0) }
        .sheet(item: $configuring) {
            WeeklyActivityConfigSheet(connection: $0, onEditActivity: { editing = $0 })
        }
        .sheet(isPresented: $showFreeLauncher) {
            FreeActivityLauncherSheet(
                onLaunch: { activity, trackSession in
                    launch(activity, source: .free, weeklyActivityID: nil, trackSession: trackSession)
                },
                onOpenWorkspace: { onSelect($0) }
            )
        }
    }

    // MARK: - Compact Header

    private var compactHeader: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let now = tl.date
            HStack(spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(greeting(for: now))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                    Text(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                    Text("W\(Week.weekNumber(for: now))")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.20), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }

                Spacer()

                // Today / Week switcher
                HStack(spacing: 2) {
                    ForEach(OverviewScope.allCases) { scope in
                        Button {
                            withAnimation(Theme.spring) {
                                overviewScope = scope
                                if scope == .today && Week.isSameWeek(viewedWeekStart, Week.start) {
                                    selectedDay = Weekday.today
                                }
                            }
                        } label: {
                            Text(scope.rawValue)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(overviewScope == scope ? Color.accentColor.opacity(0.24) : .clear, in: Capsule())
                                .foregroundStyle(overviewScope == scope ? .white : Theme.textDim)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Theme.stroke))

                // Live clock
                Text(now.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary.opacity(0.88))

                // Actions
                HStack(spacing: 6) {
                    Button(action: onOpenCommandPalette) {
                        HStack(spacing: 4) {
                            Image(systemName: "magnifyingglass")
                            Text("⌘K").font(.caption2.bold())
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Theme.stroke))
                    }
                    .buttonStyle(.plain)
                    .help("Command palette (⌘K)")

                    Button(action: onQuickCapture) {
                        Image(systemName: "square.and.pencil")
                            .font(.caption)
                            .padding(6)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Theme.stroke))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quick capture")

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.caption)
                            .padding(6)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Theme.stroke))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
                }
                .foregroundStyle(Theme.textDim)
            }
        }
    }

    private func greeting(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let base: String
        switch hour {
        case 5..<12: base = "Good morning"
        case 12..<18: base = "Good afternoon"
        case 18..<22: base = "Good evening"
        default: base = "Good night"
        }
        if let name = profiles.first?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            let first = name.split(separator: " ").first.map(String.init) ?? name
            return "\(base), \(first)"
        }
        return base
    }

    private func launch(_ activity: Activity, source: SessionSource, weeklyActivityID: UUID?, trackSession: Bool) {
        Task {
            let results = await ActivityRunner.launch(
                activity,
                source: source,
                weeklyActivityID: weeklyActivityID,
                modelContext: trackSession ? ctx : nil
            )
            let failed = results.filter { $0.error != nil }
            withAnimation(Theme.spring) {
                toast = failed.isEmpty
                    ? "Launched \(activity.title) (\(results.count))"
                    : "\(failed.count) failed: " + failed.map { "\($0.name) (\($0.error!))" }.joined(separator: ", ")
            }
            try? await Task.sleep(for: .seconds(4))
            withAnimation(Theme.spring) { toast = nil }
        }
    }
}
