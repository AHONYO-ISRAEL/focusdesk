import SwiftUI
import SwiftData

struct HomeView: View {
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Environment(\.modelContext) private var ctx
    var onSelect: (Activity) -> Void
    @State private var creating = false
    @State private var editing: Activity?
    @State private var configuring: WeeklyActivity?
    @State private var toast: String?

    private var currentPlan: WeeklyPlan? {
        plans.first { $0.isCurrentWeek }
    }

    private var weekConnections: [WeeklyActivity] {
        currentPlan?.sortedConnections ?? []
    }

    private var overall: Double {
        currentPlan?.progress ?? 0
    }

    private var todayConnections: [WeeklyActivity] {
        currentPlan?.connections(on: Weekday.today) ?? []
    }

    var body: some View {
        HStack(spacing: 0) {
            orbit.frame(maxWidth: .infinity, maxHeight: .infinity)
            side.frame(width: 310).padding(.trailing, 20).padding(.vertical, 24)
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.callout).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule()).padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $creating) {
            ActivityEditor(activity: nil) { newActivity in
                let plan = currentPlan ?? Week.ensurePlan(for: Week.start, in: ctx)
                let conn = WeeklyActivity(weeklyPlan: plan, activity: newActivity, selectedDays: [.monday, .wednesday, .friday])
                ctx.insert(conn)
                plan.connections.append(conn)
                plan.updatedAt = .now
                try? ctx.save()
                configuring = conn
            }
        }
        .sheet(item: $editing) { ActivityEditor(activity: $0) }
        .sheet(item: $configuring) { WeeklyActivityConfigSheet(connection: $0, onEditActivity: { editing = $0 }) }
    }

    // MARK: orbit
    private func pos(_ i: Int, _ n: Int, _ c: CGPoint, _ r: CGFloat, _ t: Double) -> CGPoint {
        let a = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(n) + sin(t * 0.25 + Double(i)) * 0.05
        return CGPoint(x: c.x + r * 1.15 * cos(a), y: c.y + r * sin(a) + sin(t * 0.8 + Double(i) * 1.7) * 6)
    }

    private var orbit: some View {
        GeometryReader { geo in
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let r = min(geo.size.width / 1.15, geo.size.height) * 0.33
            let n = weekConnections.count + 1
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(Array(weekConnections.enumerated()), id: \.element.id) { i, conn in
                        if let a = conn.activity {
                            let p = pos(i, n, c, r, t)
                            Path { $0.move(to: c); $0.addLine(to: p) }
                                .stroke(Color(hex: a.accentHex ?? "#7C9CFF").opacity(0.28), style: StrokeStyle(lineWidth: 1.2, dash: [3, 5]))
                            ActivityNode(
                                activity: a,
                                progress: conn.progress,
                                onOpen: { onSelect(a) },
                                onLaunch: { launch(a) },
                                onEdit: { editing = a },
                                onConfigureWeek: { configuring = conn }
                            )
                            .position(p)
                        }
                    }
                    addNode.position(pos(weekConnections.count, n, c, r, t))
                    centerNode.position(c)
                }
            }
        }
    }

    private var centerNode: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color.accentColor.opacity(0.28), Theme.surface], center: .center, startRadius: 4, endRadius: 80))
            ProgressRing(value: overall, color: .accentColor, lineWidth: 9)
            VStack(spacing: 2) {
                Text("\(Int(overall * 100))%").font(.system(size: 28, weight: .bold, design: .rounded))
                Text("WEEK \(Week.weekNumber(for: Week.start))").font(.system(size: 9, weight: .semibold)).tracking(1.5).foregroundStyle(Theme.textDim)
            }
        }
        .frame(width: 140, height: 140).shadow(color: Color.accentColor.opacity(0.3), radius: 24)
    }

    private var addNode: some View {
        Button { creating = true } label: {
            Image(systemName: "plus").font(.title2).foregroundStyle(Theme.textDim)
                .frame(width: 64, height: 64)
                .overlay(Circle().strokeBorder(Theme.textDim.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        }.buttonStyle(.plain).help("New activity")
    }

    // MARK: side panel
    private var side: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Today · \(Weekday.today.fullLabel)").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if todayConnections.isEmpty {
                        Text("No activities scheduled for \(Weekday.today.fullLabel). Connect activities to \(Weekday.today.shortLabel) in Plan.")
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                    }
                    ForEach(todayConnections) { conn in
                        let tint = Color(hex: conn.activity?.accentHex ?? "#7C9CFF")
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: conn.activity?.icon ?? "circle.fill")
                                    .foregroundStyle(tint)
                                Text(conn.activity?.title ?? "Activity")
                                    .font(.callout.weight(.semibold))
                                Spacer()
                                Text("\(conn.completedTaskCount)/\(conn.tasks.count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(Theme.textDim)
                            }
                            if conn.tasks.isEmpty {
                                Text("No shared weekly tasks yet.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                            ForEach(conn.sortedTasks) { t in
                                Button {
                                    withAnimation(Theme.spring) {
                                        t.setCompleted(!t.completed)
                                        try? ctx.save()
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: t.completed ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(tint)
                                        Text(t.title)
                                            .font(.callout)
                                            .strikethrough(t.completed)
                                            .foregroundStyle(t.completed ? Theme.textDim : .primary)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if conn.id != todayConnections.last?.id {
                            Divider().overlay(Theme.stroke)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 340)
            .card()

            TimerCard()
            Spacer()
        }
    }

    private func launch(_ a: Activity) {
        Task {
            let results = await ActivityRunner.launch(a)
            let failed = results.filter { $0.error != nil }
            withAnimation(Theme.spring) {
                toast = failed.isEmpty ? "Launched \(results.count) resources" :
                    "\(failed.count) failed: " + failed.map { "\($0.name) (\($0.error!))" }.joined(separator: ", ")
            }
            try? await Task.sleep(for: .seconds(4))
            withAnimation(Theme.spring) { toast = nil }
        }
    }
}

struct ActivityNode: View {
    let activity: Activity
    let progress: Double
    var onOpen: () -> Void
    var onLaunch: () -> Void
    var onEdit: () -> Void
    var onConfigureWeek: () -> Void
    @State private var hover = false
    private var tint: Color { Color(hex: activity.accentHex ?? "#7C9CFF") }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(Theme.surface)
                Circle().fill(tint.opacity(0.15))
                ProgressRing(value: progress, color: tint, lineWidth: 4)
                Image(systemName: activity.icon ?? "circle.fill").font(.title2).foregroundStyle(tint)
            }
            .frame(width: 84, height: 84).shadow(color: tint.opacity(hover ? 0.5 : 0.2), radius: hover ? 20 : 10)
            Text(activity.title).font(.callout.weight(.medium)).lineLimit(1)
        }
        .frame(width: 130)
        .scaleEffect(hover ? 1.1 : 1).animation(Theme.spring, value: hover)
        .onHover { hover = $0 }
        .onTapGesture(perform: onOpen)
        .contextMenu {
            Button("Configure this week…", action: onConfigureWeek)
            Button("Launch workspace", action: onLaunch)
            Button("Edit activity…", action: onEdit)
        }
    }
}
