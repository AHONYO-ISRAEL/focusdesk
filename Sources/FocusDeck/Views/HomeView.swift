import SwiftUI
import SwiftData

struct HomeView: View {
    enum OverviewScope: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "Week"
        var id: String { rawValue }
    }

    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Environment(\.modelContext) private var ctx

    var onSelect: (Activity) -> Void
    var onQuickCapture: () -> Void
    var onOpenCommandPalette: () -> Void

    @State private var viewedWeekStart: Date = Week.start
    @State private var selectedDay: Weekday = Weekday.today
    @State private var overviewScope: OverviewScope = .today
    @State private var showFreeLauncher = false
    @State private var editing: Activity?
    @State private var configuring: WeeklyActivity?
    @State private var toast: String?

    private var activePlan: WeeklyPlan? {
        plans.first { Week.isSameWeek($0.weekStart, viewedWeekStart) }
    }

    private var displayedConnections: [WeeklyActivity] {
        let base: [WeeklyActivity]
        if overviewScope == .week {
            base = activePlan?.connections ?? []
        } else {
            base = activePlan?.connections(on: selectedDay) ?? []
        }
        // Ordering: pinned -> incomplete tasks -> recently used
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

    private var totalTasksForScope: Int {
        displayedConnections.reduce(0) { $0 + $1.tasks.count }
    }

    private var completedTasksForScope: Int {
        displayedConnections.reduce(0) { $0 + $1.completedTaskCount }
    }

    private var progressForScope: Double {
        guard totalTasksForScope > 0 else { return 0 }
        return Double(completedTasksForScope) / Double(totalTasksForScope)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerRow
                weeklyOverviewStrip
                HStack(alignment: .top, spacing: 18) {
                    suggestedActivitiesSection
                    rightRail.frame(width: 280)
                }
            }
            .padding(26)
        }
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
        .sheet(isPresented: $showFreeLauncher) {
            FreeActivityLauncherSheet(
                onLaunch: { activity, trackSession in
                    launch(activity, source: .free, weeklyActivityID: nil, trackSession: trackSession)
                },
                onOpenWorkspace: { onSelect($0) }
            )
        }
        .sheet(item: $editing) { ActivityEditor(activity: $0) }
        .sheet(item: $configuring) { WeeklyActivityConfigSheet(connection: $0, onEditActivity: { editing = $0 }) }
    }

    // MARK: - Greeting & Live Clock

    private var headerRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let now = tl.date
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(greeting(for: now))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("W\(Week.weekNumber(for: now))")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.2), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                    Text(dateString(for: now))
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                }

                Spacer()

                // Quick actions
                HStack(spacing: 8) {
                    Button(action: onOpenCommandPalette) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                            Text("⌘K").font(.caption.bold())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Theme.surface.opacity(0.85), in: Capsule())
                        .overlay(Capsule().stroke(Theme.stroke))
                    }
                    .buttonStyle(.plain)
                    .help("Command palette (⌘K)")

                    Button(action: onQuickCapture) {
                        Image(systemName: "square.and.pencil")
                            .padding(8)
                            .background(Theme.surface.opacity(0.85), in: Circle())
                            .overlay(Circle().stroke(Theme.stroke))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quick capture")
                    .help("Quick capture")
                }

                // Live local clock
                Text(timeString(for: now))
                    .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Theme.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke))
            }
        }
    }

    // MARK: - Compact Weekly Overview Strip

    private var weeklyOverviewStrip: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Button {
                    withAnimation(Theme.spring) {
                        viewedWeekStart = Week.shift(viewedWeekStart, byWeeks: -1)
                    }
                } label: {
                    Image(systemName: "chevron.left").frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous week")

                Text("W\(Week.weekNumber(for: viewedWeekStart))")
                    .font(.caption.bold())
                    .foregroundStyle(Theme.textDim)
                    .frame(width: 34)

                Button {
                    withAnimation(Theme.spring) {
                        viewedWeekStart = Week.shift(viewedWeekStart, byWeeks: 1)
                    }
                } label: {
                    Image(systemName: "chevron.right").frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next week")
            }

            // 7-day horizontal strip with activity color dots
            HStack(spacing: 8) {
                ForEach(Weekday.allCases) { day in
                    let isToday = Week.isSameWeek(viewedWeekStart, Week.start) && day == Weekday.today
                    let isSelected = overviewScope == .today && selectedDay == day
                    let dayConns = activePlan?.connections(on: day) ?? []

                    Button {
                        withAnimation(Theme.spring) {
                            overviewScope = .today
                            selectedDay = day
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Text(day.shortLabel.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.6)
                                .foregroundStyle(isToday ? Color.accentColor : (isSelected ? .white : Theme.textDim))

                            HStack(spacing: 3) {
                                if dayConns.isEmpty {
                                    Circle()
                                        .fill(Color.white.opacity(0.10))
                                        .frame(width: 6, height: 6)
                                } else {
                                    ForEach(dayConns.prefix(4)) { conn in
                                        let tint = Color(hex: conn.activity?.accentHex ?? Theme.primaryHex)
                                        Circle()
                                            .fill(conn.progress >= 1 ? tint : tint.opacity(0.75))
                                            .frame(width: 7, height: 7)
                                            .overlay(
                                                Circle().stroke(.white, lineWidth: conn.progress >= 1 ? 1 : 0)
                                            )
                                    }
                                }
                            }
                            .frame(height: 10)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.20) : (isToday ? Color.accentColor.opacity(0.08) : .clear))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? Color.accentColor.opacity(0.65) : (isToday ? Color.accentColor.opacity(0.32) : .clear), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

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
                            .padding(.vertical, 5)
                            .background(overviewScope == scope ? Color.accentColor.opacity(0.22) : .clear, in: Capsule())
                            .foregroundStyle(overviewScope == scope ? .white : Theme.textDim)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Theme.bg.opacity(0.55), in: Capsule())

            // Compact weekly progress ring
            HStack(spacing: 6) {
                ProgressRing(value: activePlan?.progress ?? 0, color: .accentColor, lineWidth: 3.5)
                    .frame(width: 28, height: 28)
                Text("\(Int((activePlan?.progress ?? 0) * 100))%")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(Theme.textDim)
            }
        }
        .card(padding: 12)
    }

    // MARK: - Suggested Activities

    private var suggestedActivitiesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(overviewScope == .week ? "This week" : (selectedDay == Weekday.today && Week.isSameWeek(viewedWeekStart, Week.start) ? "Today's activities" : selectedDay.fullLabel))
                    .font(.headline)
                Spacer()
                Button {
                    showFreeLauncher = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.accentColor, in: Circle())
                            .shadow(color: Color.accentColor.opacity(0.6), radius: 8)
                        Text("Start something else")
                            .font(.callout.weight(.medium))
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 12)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(Color.accentColor.opacity(0.35)))
                }
                .buttonStyle(.plain)
            }

            if displayedConnections.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.title)
                        .foregroundStyle(Color.accentColor.opacity(0.8))
                    Text("Nothing scheduled for \(overviewScope == .week ? "this week" : selectedDay.fullLabel)")
                        .font(.callout.weight(.medium))
                    Button("Start a free activity") {
                        showFreeLauncher = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                    ForEach(displayedConnections) { conn in
                        if let activity = conn.activity {
                            ActivityFolderTile(
                                activity: activity,
                                progress: conn.progress,
                                taskBadge: "\(conn.completedTaskCount)/\(conn.tasks.count) tasks",
                                onOpen: { onSelect(activity) },
                                onLaunch: {
                                    launch(activity, source: .scheduled, weeklyActivityID: conn.id, trackSession: true)
                                }
                            )
                            .contextMenu {
                                Button("Launch workspace") {
                                    launch(activity, source: .scheduled, weeklyActivityID: conn.id, trackSession: true)
                                }
                                Button("Open workspace") { onSelect(activity) }
                                Button("Configure this week…") { configuring = conn }
                                Button(activity.isPinned ? "Unpin" : "Pin to top") {
                                    activity.isPinned.toggle()
                                    try? ctx.save()
                                }
                                Divider()
                                Button("Edit activity…") { editing = activity }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Right Rail (Compact Daily Progress + Focus Timer)

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Compact daily progress
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(value: progressForScope, color: .accentColor, lineWidth: 6)
                    Text("\(Int(progressForScope * 100))%")
                        .font(.caption.bold().monospacedDigit())
                }
                .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 4) {
                    Text(overviewScope == .week ? "Weekly progress" : "Daily progress")
                        .font(.callout.weight(.semibold))
                    Text("\(completedTasksForScope) completed")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                    Text("\(max(0, totalTasksForScope - completedTasksForScope)) remaining")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
            }
            .card(tint: .accentColor)

            // Active shared tasks quick checklist
            let activeTasks = displayedConnections.flatMap { conn in
                conn.sortedTasks.map { (conn, $0) }
            }
            if !activeTasks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Shared tasks").font(.caption.bold()).foregroundStyle(Theme.textDim)
                    ForEach(activeTasks.prefix(8), id: \.1.id) { conn, task in
                        let tint = Color(hex: conn.activity?.accentHex ?? Theme.primaryHex)
                        Button {
                            withAnimation(Theme.spring) {
                                task.setCompleted(!task.completed)
                                try? ctx.save()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                    .font(.caption)
                                    .foregroundStyle(task.completed ? tint : Theme.textDim)
                                Text(task.title)
                                    .font(.caption)
                                    .strikethrough(task.completed)
                                    .foregroundStyle(task.completed ? Theme.textDim : .primary)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()
            }

            TimerCard()
        }
    }

    // MARK: - Formatting & Actions

    private func greeting(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        case 18..<22: return "Good evening"
        default: return "Good night"
        }
    }

    private func dateString(for date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func timeString(for date: Date) -> String {
        date.formatted(.dateTime.hour().minute().second())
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
