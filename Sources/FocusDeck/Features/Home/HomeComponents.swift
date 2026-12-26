import SwiftUI
import SwiftData

// MARK: - Weekly Strip

/// Compact 7-day horizontal strip with weekday initials, date numbers, today highlight, activity dots, and week navigation.
struct WeeklyStripView: View {
    @Binding var viewedWeekStart: Date
    @Binding var selectedDay: Weekday
    @Binding var scope: HomeView.OverviewScope
    let plan: WeeklyPlan?

    private func date(for day: Weekday) -> Date {
        Week.calendar.date(byAdding: .day, value: day.index, to: Week.start(of: viewedWeekStart)) ?? viewedWeekStart
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Button {
                    withAnimation(Theme.spring) {
                        viewedWeekStart = Week.shift(viewedWeekStart, byWeeks: -1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textDim)
                .accessibilityLabel("Previous week")

                Button {
                    withAnimation(Theme.spring) {
                        viewedWeekStart = Week.start
                        selectedDay = Weekday.today
                    }
                } label: {
                    Text("W\(Week.weekNumber(for: viewedWeekStart))")
                        .font(.caption.bold())
                        .foregroundStyle(Week.isSameWeek(viewedWeekStart, Week.start) ? Color.accentColor : Theme.textDim)
                        .frame(minWidth: 34)
                }
                .buttonStyle(.plain)
                .help("Jump to current week")

                Button {
                    withAnimation(Theme.spring) {
                        viewedWeekStart = Week.shift(viewedWeekStart, byWeeks: 1)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textDim)
                .accessibilityLabel("Next week")
            }

            HStack(spacing: 6) {
                ForEach(Weekday.allCases) { day in
                    let dayDate = date(for: day)
                    let dayNumber = Calendar.current.component(.day, from: dayDate)
                    let isToday = Week.isSameWeek(viewedWeekStart, Week.start) && day == Weekday.today
                    let isSelected = scope == .today && selectedDay == day
                    let dayConns = plan?.connections(on: day) ?? []
                    let allDone = !dayConns.isEmpty && dayConns.allSatisfy { !$0.tasks.isEmpty && $0.progress >= 1 }

                    Button {
                        withAnimation(Theme.spring) {
                            scope = .today
                            selectedDay = day
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Text(day.tinyLabel)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(isToday ? Color.accentColor : (isSelected ? .white : Theme.textMuted))

                            ZStack {
                                if isToday {
                                    Circle()
                                        .fill(Color.accentColor.opacity(isSelected ? 0.35 : 0.16))
                                        .frame(width: 24, height: 24)
                                }
                                Text("\(dayNumber)")
                                    .font(.system(size: 12, weight: isToday || isSelected ? .bold : .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(isToday || isSelected ? .white : Theme.textDim)
                            }
                            .frame(height: 24)

                            HStack(spacing: 3) {
                                if dayConns.isEmpty {
                                    Circle()
                                        .fill(Color.white.opacity(0.08))
                                        .frame(width: 5, height: 5)
                                } else {
                                    ForEach(dayConns.prefix(4)) { conn in
                                        let tint = Color(hex: conn.activity?.accentHex ?? Theme.primaryHex)
                                        Circle()
                                            .fill(conn.progress >= 1 ? tint : tint.opacity(0.75))
                                            .frame(width: 5.5, height: 5.5)
                                    }
                                    if allDone {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 6, weight: .bold))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                }
                            }
                            .frame(height: 8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : .clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? Color.accentColor.opacity(0.55) : (isToday ? Color.accentColor.opacity(0.28) : .clear), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.fullLabel) \(dayNumber), \(dayConns.count) activities")
                }
            }

            HStack(spacing: 6) {
                ProgressRing(value: plan?.progress ?? 0, color: .accentColor, lineWidth: 3)
                    .frame(width: 24, height: 24)
                Text("\(Int((plan?.progress ?? 0) * 100))%")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(Theme.textDim)
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .background(Theme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke))
    }
}

// MARK: - Activity Constellation

/// Animated orbital constellation displaying activities connected to the selected WeeklyPlan.
struct ActivityConstellationView: View {
    let weekNumber: Int
    let connections: [WeeklyActivity]
    let overallProgress: Double
    var onOpenActivity: (Activity) -> Void
    var onLaunchActivity: (Activity, WeeklyActivity) -> Void
    var onEditActivity: (Activity) -> Void
    var onConfigureConnection: (WeeklyActivity) -> Void
    var onAddActivity: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = max(110, min(geo.size.width / 1.24, geo.size.height * 0.96) * 0.36)
            let count = connections.count + 1

            if reduceMotion {
                constellationContent(time: 0, center: center, radius: radius, count: count)
            } else {
                TimelineView(.animation) { timeline in
                    constellationContent(
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        center: center,
                        radius: radius,
                        count: count
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func orbitPosition(index: Int, total: Int, center: CGPoint, radius: CGFloat, time: Double) -> CGPoint {
        let sway = reduceMotion ? 0 : sin(time * 0.22 + Double(index) * 1.1) * 0.04
        let bob = reduceMotion ? 0 : sin(time * 0.72 + Double(index) * 1.65) * 5.5
        let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(total, 1)) + sway
        return CGPoint(
            x: center.x + radius * 1.14 * cos(angle),
            y: center.y + radius * sin(angle) + bob
        )
    }

    @ViewBuilder
    private func constellationContent(time: Double, center: CGPoint, radius: CGFloat, count: Int) -> some View {
        let breathing = reduceMotion ? 1.0 : (1.0 + sin(time * 0.9) * 0.025)

        ZStack {
            // Subtle orbital ring guide
            Ellipse()
                .stroke(Color.white.opacity(0.04), style: StrokeStyle(lineWidth: 1, dash: [2, 8]))
                .frame(width: radius * 2.28, height: radius * 2.0)
                .position(center)

            // Dashed connection lines from center to orbital nodes
            ForEach(Array(connections.enumerated()), id: \.element.id) { index, conn in
                if let activity = conn.activity {
                    let point = orbitPosition(index: index, total: count, center: center, radius: radius, time: time)
                    Path { path in
                        path.move(to: center)
                        path.addLine(to: point)
                    }
                    .stroke(
                        Color(hex: activity.accentHex ?? Theme.primaryHex).opacity(0.24),
                        style: StrokeStyle(lineWidth: 1.1, dash: [4, 6])
                    )
                }
            }

            // Subtle dashed line for the Add node
            let addPoint = orbitPosition(index: connections.count, total: count, center: center, radius: radius, time: time)
            Path { path in
                path.move(to: center)
                path.addLine(to: addPoint)
            }
            .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 1, dash: [3, 6]))

            // Central weekly progress node
            centralNode(breathing: breathing)
                .position(center)

            // Orbital Activity nodes
            ForEach(Array(connections.enumerated()), id: \.element.id) { index, conn in
                if let activity = conn.activity {
                    let point = orbitPosition(index: index, total: count, center: center, radius: radius, time: time)
                    ActivityNode(
                        activity: activity,
                        progress: conn.progress,
                        onOpen: { onOpenActivity(activity) },
                        onLaunch: { onLaunchActivity(activity, conn) },
                        onEdit: { onEditActivity(activity) },
                        onConfigureWeek: { onConfigureConnection(conn) }
                    )
                    .position(point)
                    .transition(.scale.combined(with: .opacity))
                }
            }

            // Orbital Add node
            addNode
                .position(addPoint)

            // Subtle invitation when week has no connections yet
            if connections.isEmpty {
                VStack(spacing: 6) {
                    Text("No activities connected to W\(weekNumber)")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Button("Add your first activity", action: onAddActivity)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke))
                .position(x: center.x, y: center.y + 128)
            }
        }
        .animation(reduceMotion ? nil : Theme.spring, value: connections.count)
    }

    private func centralNode(breathing: Double) -> some View {
        ZStack {
            // Soft ambient glow halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.accentColor.opacity(0.28), Color.accentColor.opacity(0.05), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 112
                    )
                )
                .frame(width: 210, height: 210)
                .scaleEffect(breathing)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.accentColor.opacity(0.30), Theme.surface.opacity(0.95)],
                        center: .center,
                        startRadius: 6,
                        endRadius: 82
                    )
                )
                .overlay(Circle().stroke(Color.accentColor.opacity(0.28), lineWidth: 1))

            ProgressRing(value: overallProgress, color: .accentColor, lineWidth: 9)

            VStack(spacing: 2) {
                Text("\(Int(overallProgress * 100))%")
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                Text("WEEK \(weekNumber)")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textDim)
            }
        }
        .frame(width: 146, height: 146)
        .shadow(color: Color.accentColor.opacity(0.34), radius: 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Week \(weekNumber) progress")
        .accessibilityValue("\(Int(overallProgress * 100)) percent")
    }

    private var addNode: some View {
        Button(action: onAddActivity) {
            ZStack {
                Circle()
                    .fill(Theme.surface.opacity(0.45))
                Circle()
                    .strokeBorder(Theme.textDim.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textDim)
            }
            .frame(width: 62, height: 62)
        }
        .buttonStyle(.plain)
        .help("Create an activity and connect it to this week")
        .accessibilityLabel("Add activity to week")
    }
}

// MARK: - Orbital Activity Node

struct ActivityNode: View {
    let activity: Activity
    let progress: Double
    var onOpen: () -> Void
    var onLaunch: () -> Void
    var onEdit: () -> Void
    var onConfigureWeek: () -> Void

    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { Color(hex: activity.accentHex ?? Theme.primaryHex) }
    private var canLaunch: Bool {
        !(activity.workspace?.resources.filter { $0.type != .note }.isEmpty ?? true)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [tint.opacity(hover ? 0.30 : 0.18), Theme.surface.opacity(0.85)],
                                center: .center,
                                startRadius: 4,
                                endRadius: 46
                            )
                        )
                    ProgressRing(value: progress, color: tint, lineWidth: 4)
                    Image(systemName: activity.icon ?? "folder.fill")
                        .font(.title2)
                        .foregroundStyle(tint)
                }
                .frame(width: 86, height: 86)
                .shadow(color: tint.opacity(hover ? 0.55 : 0.22), radius: hover ? 22 : 12)

                // Hover launch affordance
                if hover && canLaunch {
                    Button(action: onLaunch) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(tint, in: Circle())
                            .overlay(Circle().stroke(Theme.bg, lineWidth: 2))
                            .shadow(color: tint.opacity(0.6), radius: 6)
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityLabel("Launch \(activity.title)")
                }
            }

            VStack(spacing: 1) {
                Text(activity.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                if activity.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(tint.opacity(0.85))
                }
            }
        }
        .frame(width: 126)
        .scaleEffect(hover && !reduceMotion ? 1.09 : 1)
        .animation(reduceMotion ? nil : Theme.spring, value: hover)
        .onHover { hover = $0 }
        .onTapGesture(perform: onOpen)
        .contextMenu {
            Button("Configure this week…", action: onConfigureWeek)
            if canLaunch {
                Button("Launch workspace", action: onLaunch)
            }
            Button("Edit activity…", action: onEdit)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(activity.title), \(Int(progress * 100)) percent")
    }
}

// MARK: - Daily Activity Panel

struct DailyActivityPanel: View {
    let title: String
    let connections: [WeeklyActivity]
    let onToggleTask: (WeeklyTask) -> Void
    let onOpenActivity: (Activity) -> Void
    let onLaunchActivity: (Activity, WeeklyActivity) -> Void
    let onConfigureConnection: (WeeklyActivity) -> Void
    let onStartSomethingElse: () -> Void

    @State private var collapsedIDs: Set<UUID> = []

    private var totalTasks: Int { connections.reduce(0) { $0 + $1.tasks.count } }
    private var completedTasks: Int { connections.reduce(0) { $0 + $1.completedTaskCount } }
    private var progress: Double { totalTasks == 0 ? 0 : Double(completedTasks) / Double(totalTasks) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Today / selected day header + compact completion ring
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text("\(completedTasks)/\(totalTasks) tasks")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                ZStack {
                    ProgressRing(value: progress, color: .accentColor, lineWidth: 4)
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                }
                .frame(width: 40, height: 40)
            }

            // Collapsible activity sections & shared weekly tasks
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if connections.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor.opacity(0.8))
                            Text("Nothing scheduled")
                                .font(.callout.weight(.medium))
                            Text("Launch any activity freely below.")
                                .font(.caption)
                                .foregroundStyle(Theme.textDim)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(connections) { conn in
                            if let activity = conn.activity {
                                activitySection(conn: conn, activity: activity)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)

            // Free activity launcher ("Start something else")
            Button(action: onStartSomethingElse) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.24))
                        Image(systemName: "plus")
                            .font(.caption.bold())
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 26, height: 26)
                    .shadow(color: Color.accentColor.opacity(0.45), radius: 8)

                    VStack(alignment: .leading, spacing: 0) {
                        Text("Start something else")
                            .font(.callout.weight(.medium))
                        Text("Launch without editing this week")
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.accentColor.opacity(0.28)))
            }
            .buttonStyle(.plain)

            // Compact focus timer
            TimerCard()
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .background(Theme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.stroke))
    }

    private func activitySection(conn: WeeklyActivity, activity: Activity) -> some View {
        let tint = Color(hex: activity.accentHex ?? Theme.primaryHex)
        let isCollapsed = collapsedIDs.contains(conn.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(Theme.spring) {
                        if isCollapsed { collapsedIDs.remove(conn.id) }
                        else { collapsedIDs.insert(conn.id) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: activity.icon ?? "folder.fill")
                            .font(.caption)
                            .foregroundStyle(tint)
                        Text(activity.title)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Text("\(conn.completedTaskCount)/\(conn.tasks.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.textDim)
                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                .buttonStyle(.plain)

                if activity.workspace != nil {
                    Button {
                        onLaunchActivity(activity, conn)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(tint)
                    }
                    .buttonStyle(.borderless)
                    .help("Launch \(activity.title)")
                }
            }

            if !isCollapsed {
                if conn.tasks.isEmpty {
                    Text("No shared weekly tasks")
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                        .padding(.leading, 22)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(conn.sortedTasks) { task in
                            Button {
                                onToggleTask(task)
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                        .foregroundStyle(task.completed ? tint : Theme.textDim)
                                        .padding(.top, 1)
                                    Text(task.title)
                                        .font(.caption)
                                        .strikethrough(task.completed)
                                        .foregroundStyle(task.completed ? Theme.textDim : .primary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 6)
                }

                HStack(spacing: 10) {
                    Button("Open") { onOpenActivity(activity) }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .foregroundStyle(tint)
                    Button("Configure") { onConfigureConnection(conn) }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .foregroundStyle(Theme.textDim)
                }
                .padding(.leading, 6)
            }
        }
        .padding(11)
        .background(Theme.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(tint.opacity(0.22)))
    }
}
