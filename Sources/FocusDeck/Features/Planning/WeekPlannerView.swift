import SwiftUI
import SwiftData

enum PlannerMode: String, CaseIterable, Identifiable {
    case canvas = "Canvas"
    case daily = "Daily View"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .canvas: "point.3.connected.trianglepath.dotted"
        case .daily: "calendar.day.timeline.left"
        }
    }
}

/// Visual node-based weekly planner (Blender Shader Editor / n8n / Caelestia Shell aesthetic).
/// Activities connect to the central Week node once; selected weekdays control where they appear;
/// tasks are shared across all selected days.
struct WeekPlannerView: View {
    var initialWeekStart: Date? = nil
    var objectiveContext: ObjectivePlanningContext? = nil
    @Query(sort: \Activity.title) private var allActivities: [Activity]
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var allPlans: [WeeklyPlan]
    @Query(sort: \WeekTemplate.updatedAt, order: .reverse) private var templates: [WeekTemplate]
    @Environment(\.modelContext) private var ctx

    @State private var currentWeekStart: Date = Week.start
    @State private var mode: PlannerMode = .canvas
    @State private var configuringConnection: WeeklyActivity?
    @State private var showConnectSheet = false
    @State private var showTemplatesSheet = false
    @State private var showSaveTemplateSheet = false
    @State private var creatingActivity = false
    @State private var editingActivity: Activity?
    @State private var draggingOffsets: [UUID: CGSize] = [:]
    @State private var hoveredConnectionID: UUID?
    @State private var toast: String?
    @State private var dragConnectingActivity: Activity?
    @State private var dragWireLocation: CGPoint = .zero

    private var activePlan: WeeklyPlan? {
        allPlans.first { Week.isSameWeek($0.weekStart, currentWeekStart) }
    }

    private var connections: [WeeklyActivity] {
        activePlan?.sortedConnections ?? []
    }

    private var unconnectedActivities: [Activity] {
        let connectedIDs = Set(connections.compactMap { $0.activity?.id })
        return allActivities.filter { !connectedIDs.contains($0.id) }
    }

    private var sourceTemplateName: String? {
        guard let tid = activePlan?.templateID else { return nil }
        return templates.first { $0.id == tid }?.name
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 12)

            Group {
                switch mode {
                case .canvas:
                    canvasView
                case .daily:
                    dailyView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .onAppear {
            if let initialWeekStart {
                currentWeekStart = Week.start(of: initialWeekStart)
            }
            _ = Week.ensurePlan(for: currentWeekStart, in: ctx)
            if let objCtx = objectiveContext,
               let actID = objCtx.activityID,
               let act = allActivities.first(where: { $0.id == actID }),
               let plan = Week.findPlan(for: currentWeekStart, in: ctx) {
                if let existing = plan.connections.first(where: { $0.activity?.id == act.id }) {
                    configuringConnection = existing
                } else {
                    connect(act, to: plan, openPopup: true)
                }
            }
        }
        .onChange(of: initialWeekStart) { _, newStart in
            if let newStart {
                withAnimation(Theme.spring) {
                    currentWeekStart = Week.start(of: newStart)
                }
            }
        }
        .onChange(of: currentWeekStart) { _, newStart in
            _ = Week.ensurePlan(for: newStart, in: ctx)
            draggingOffsets = [:]
        }
        .sheet(item: $configuringConnection) { conn in
            WeeklyActivityConfigSheet(
                connection: conn,
                onEditActivity: { editingActivity = $0 }
            )
        }
        .sheet(isPresented: $showConnectSheet) {
            let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
            ConnectActivitySheet(
                plan: plan,
                unconnectedActivities: unconnectedActivities,
                onConnect: { activity in
                    connect(activity, to: plan, openPopup: true)
                },
                onCreateNew: {
                    creatingActivity = true
                }
            )
        }
        .sheet(isPresented: $showTemplatesSheet) {
            let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
            WeekTemplatesSheet(targetPlan: plan)
        }
        .sheet(isPresented: $showSaveTemplateSheet) {
            let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
            SaveAsTemplateSheet(plan: plan)
        }
        .sheet(isPresented: $creatingActivity) {
            ActivityEditor(activity: nil) { newActivity in
                let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
                connect(newActivity, to: plan, openPopup: true)
            }
        }
        .sheet(item: $editingActivity) { activity in
            ActivityEditor(activity: activity)
        }
    }

    // MARK: - Top Toolbar (Caelestia-inspired floating pills)

    private var toolbar: some View {
        HStack(spacing: 12) {
            // Week navigator pill
            HStack(spacing: 8) {
                Button {
                    withAnimation(Theme.spring) {
                        currentWeekStart = Week.shift(currentWeekStart, byWeeks: -1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Text("Week \(Week.weekNumber(for: currentWeekStart))")
                            .font(.headline)
                        if Week.isSameWeek(currentWeekStart, Week.start) {
                            Text("CURRENT")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.8)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.22), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    Text(Week.dateRange(for: currentWeekStart))
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(minWidth: 150)

                Button {
                    withAnimation(Theme.spring) {
                        currentWeekStart = Week.shift(currentWeekStart, byWeeks: 1)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                if !Week.isSameWeek(currentWeekStart, Week.start) {
                    Button("Today") {
                        withAnimation(Theme.spring) { currentWeekStart = Week.start }
                    }
                    .buttonStyle(.borderless)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.surface.opacity(0.9), in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke))

            // Mode switcher pill
            HStack(spacing: 4) {
                ForEach(PlannerMode.allCases) { m in
                    Button {
                        withAnimation(Theme.spring) { mode = m }
                    } label: {
                        Label(m.rawValue, systemImage: m.symbol)
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(mode == m ? Color.accentColor.opacity(0.22) : .clear, in: Capsule())
                            .foregroundStyle(mode == m ? Color.white : Theme.textDim)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Theme.surface.opacity(0.9), in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke))

            Spacer()

            Button {
                showTemplatesSheet = true
            } label: {
                Label("Templates", systemImage: "square.on.square")
            }
            .buttonStyle(.bordered)

            Button {
                showSaveTemplateSheet = true
            } label: {
                Label("Save template", systemImage: "bookmark")
            }
            .buttonStyle(.bordered)
            .disabled(connections.isEmpty)

            Button {
                showConnectSheet = true
            } label: {
                Label("Connect activity", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    // MARK: - Node-Based Canvas (Blender Shader Editor / n8n style)

    private var canvasView: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: (geo.size.height - (unconnectedActivities.isEmpty ? 0 : 72)) / 2)

            ZStack {
                dotGridBackground

                // Temporary wire when dragging from unconnected tray
                if let draggingAct = dragConnectingActivity {
                    let start = CGPoint(x: center.x, y: geo.size.height - 46)
                    bezierPath(from: start, to: dragWireLocation)
                        .stroke(
                            Color(hex: draggingAct.accentHex ?? "#7C9CFF"),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 5])
                        )
                }

                // Connection wires (rendered beneath nodes)
                ForEach(Array(connections.enumerated()), id: \.element.id) { index, conn in
                    let nodePos = positionForConnection(conn, index: index, total: connections.count, center: center, size: geo.size)
                    let tint = Color(hex: conn.activity?.accentHex ?? "#7C9CFF")
                    let isHovered = hoveredConnectionID == conn.id
                    let startSocket = socketPoint(from: nodePos, toward: center, halfWidth: 112)
                    let endSocket = socketPoint(from: center, toward: nodePos, halfWidth: 105)
                    let mid = midpoint(from: startSocket, to: endSocket)

                    ZStack {
                        // Subtle glow wire
                        bezierPath(from: startSocket, to: endSocket)
                            .stroke(tint.opacity(isHovered ? 0.45 : 0.16), style: StrokeStyle(lineWidth: isHovered ? 10 : 6, lineCap: .round))

                        // Main connection wire
                        bezierPath(from: startSocket, to: endSocket)
                            .stroke(tint.opacity(isHovered ? 1 : 0.7), style: StrokeStyle(lineWidth: isHovered ? 3 : 2, lineCap: .round))

                        // Clickable midpoint badge to edit connection configuration
                        Button {
                            configuringConnection = conn
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 9, weight: .bold))
                                Text("\(conn.selectedDays.count)d · \(conn.completedTaskCount)/\(conn.tasks.count)")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.surface.opacity(0.95), in: Capsule())
                            .overlay(Capsule().stroke(tint.opacity(isHovered ? 1 : 0.55), lineWidth: isHovered ? 1.5 : 1))
                            .foregroundStyle(isHovered ? Color.white : tint)
                            .shadow(color: tint.opacity(isHovered ? 0.4 : 0.1), radius: 8)
                        }
                        .buttonStyle(.plain)
                        .position(mid)
                        .onHover { hoveredConnectionID = $0 ? conn.id : (hoveredConnectionID == conn.id ? nil : hoveredConnectionID) }
                        .help("Click to configure this weekly activity")
                    }
                }

                // Central Week node
                weekNodeView(plan: activePlan)
                    .position(center)

                // Connected Activity nodes
                ForEach(Array(connections.enumerated()), id: \.element.id) { index, conn in
                    let nodePos = positionForConnection(conn, index: index, total: connections.count, center: center, size: geo.size)
                    activityNodeCard(conn)
                        .position(nodePos)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    draggingOffsets[conn.id] = value.translation
                                }
                                .onEnded { value in
                                    let base = baseOffset(for: conn, index: index, total: connections.count, size: geo.size)
                                    conn.canvasX = Double(base.width + value.translation.width)
                                    conn.canvasY = Double(base.height + value.translation.height)
                                    draggingOffsets[conn.id] = nil
                                    try? ctx.save()
                                }
                        )
                }

                // Empty canvas hint
                if connections.isEmpty {
                    VStack(spacing: 8) {
                        Text("No activities connected to Week \(Week.weekNumber(for: currentWeekStart))")
                            .font(.callout.weight(.medium))
                        Text("Connect an activity or apply a routine template to begin planning.")
                            .font(.caption)
                            .foregroundStyle(Theme.textDim)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke))
                    .position(x: center.x, y: center.y + 150)
                }

                // Bottom dock for unconnected activities
                if !unconnectedActivities.isEmpty {
                    unconnectedDock(center: center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 16)
                        .padding(.horizontal, 24)
                }
            }
            .coordinateSpace(name: "plannerCanvas")
        }
    }

    private var dotGridBackground: some View {
        Canvas { context, size in
            let spacing: CGFloat = 28
            let dotColor = Color.white.opacity(0.08)
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    let rect = CGRect(x: x - 1, y: y - 1, width: 2, height: 2)
                    context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                    x += spacing
                }
                y += spacing
            }
        }
        .background(Theme.bg)
    }

    private func weekNodeView(plan: WeeklyPlan?) -> some View {
        let progress = plan?.progress ?? 0
        let completed = plan?.completedTaskCount ?? 0
        let total = plan?.totalTaskCount ?? 0
        let count = plan?.connections.count ?? 0

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                Text("WEEK \(Week.weekNumber(for: currentWeekStart))")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Color.accentColor)
                Spacer()
                Text(Week.dateRange(for: currentWeekStart))
                    .font(.caption2)
                    .foregroundStyle(Theme.textDim)
            }

            Divider().overlay(Theme.stroke)

            ZStack {
                ProgressRing(value: progress, color: .accentColor, lineWidth: 8)
                VStack(spacing: 1) {
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("\(completed)/\(total) tasks")
                        .font(.caption2)
                        .foregroundStyle(Theme.textDim)
                }
            }
            .frame(width: 106, height: 106)

            HStack {
                Label("\(count) connected", systemImage: "link")
                    .font(.caption2)
                    .foregroundStyle(Theme.textDim)
                Spacer()
                if let tpl = sourceTemplateName {
                    Text(tpl)
                        .font(.caption2)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(16)
        .frame(width: 210)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.surface.opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RadialGradient(colors: [Color.accentColor.opacity(0.22), .clear], center: .center, startRadius: 10, endRadius: 140))
                )
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.accentColor.opacity(0.55), lineWidth: 1.5))
        )
        .shadow(color: Color.accentColor.opacity(0.22), radius: 22, y: 8)
    }

    private func activityNodeCard(_ conn: WeeklyActivity) -> some View {
        let activity = conn.activity
        let tint = Color(hex: activity?.accentHex ?? "#7C9CFF")
        let selected = conn.selectedDaysSet

        return VStack(alignment: .leading, spacing: 10) {
            // Node header bar (Blender / n8n style)
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(0.22))
                    Image(systemName: activity?.icon ?? "circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                }
                .frame(width: 26, height: 26)

                Text(activity?.title ?? "Activity")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Text("\(Int(conn.progress * 100))%")
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(tint)
            }

            // Progress bar + shared task summary
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: conn.progress)
                    .tint(tint)
                HStack {
                    Text("\(conn.completedTaskCount)/\(conn.tasks.count) shared tasks")
                        .font(.caption2)
                        .foregroundStyle(Theme.textDim)
                    Spacer()
                    if conn.notes != nil {
                        Image(systemName: "note.text")
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)
                    }
                }
            }

            // Active weekday pills
            HStack(spacing: 4) {
                ForEach(Weekday.allCases) { day in
                    let isOn = selected.contains(day)
                    Text(day.tinyLabel)
                        .font(.system(size: 10, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isOn ? tint.opacity(0.32) : Theme.bg.opacity(0.45))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(isOn ? tint.opacity(0.8) : Theme.stroke)
                        )
                        .foregroundStyle(isOn ? Color.white : Theme.textDim.opacity(0.5))
                }
            }
        }
        .padding(12)
        .frame(width: 224)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface.opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(tint.opacity(0.35), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        .onTapGesture {
            configuringConnection = conn
        }
        .contextMenu {
            Button("Configure weekly activity…") { configuringConnection = conn }
            if let activity {
                if activity.workspace != nil {
                    Button("Launch workspace") { launch(activity) }
                }
                Button("Edit activity…") { editingActivity = activity }
            }
            Divider()
            Button("Reset node position") {
                conn.canvasX = nil
                conn.canvasY = nil
                try? ctx.save()
            }
            Button("Disconnect from week", role: .destructive) {
                ctx.delete(conn)
                activePlan?.updatedAt = .now
                try? ctx.save()
            }
        }
    }

    private func unconnectedDock(center: CGPoint) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Label("Available:", systemImage: "tray")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textDim)

                ForEach(unconnectedActivities) { activity in
                    let tint = Color(hex: activity.accentHex ?? "#7C9CFF")
                    Button {
                        let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
                        connect(activity, to: plan, openPopup: true)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: activity.icon ?? "circle.fill")
                                .font(.caption)
                                .foregroundStyle(tint)
                            Text(activity.title)
                                .font(.caption.weight(.medium))
                            Image(systemName: "plus.circle.fill")
                                .font(.caption)
                                .foregroundStyle(tint.opacity(0.85))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Theme.surface.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(tint.opacity(0.4)))
                    }
                    .buttonStyle(.plain)
                    .help("Click or drag onto the Week node to connect")
                    .gesture(
                        DragGesture(coordinateSpace: .named("plannerCanvas"))
                            .onChanged { value in
                                dragConnectingActivity = activity
                                dragWireLocation = value.location
                            }
                            .onEnded { value in
                                let dist = hypot(value.location.x - center.x, value.location.y - center.y)
                                dragConnectingActivity = nil
                                if dist < 140 {
                                    let plan = activePlan ?? Week.ensurePlan(for: currentWeekStart, in: ctx)
                                    connect(activity, to: plan, openPopup: true)
                                }
                            }
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.surface.opacity(0.85), in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Daily View (Derived Perspective Over Shared Weekly Tasks)

    private var dailyView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(Color.accentColor)
                Text("Each day displays activities scheduled on that weekday with their shared weekly task list. Completing a task updates it across the entire week.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }
            .padding(.horizontal, 24)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Weekday.allCases) { day in
                        dayColumn(day)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    private func dayColumn(_ day: Weekday) -> some View {
        let dayConnections = activePlan?.connections(on: day) ?? []
        let isToday = Week.isSameWeek(currentWeekStart, Week.start) && day == Weekday.today

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(day.fullLabel)
                    .font(.headline)
                    .foregroundStyle(isToday ? Color.accentColor : .primary)
                Spacer()
                Text("\(dayConnections.count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(isToday ? Color.accentColor.opacity(0.22) : Theme.bg.opacity(0.6), in: Capsule())
                    .foregroundStyle(isToday ? Color.accentColor : Theme.textDim)
            }

            if dayConnections.isEmpty {
                Text("No activities scheduled")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                    .padding(.vertical, 8)
            } else {
                ForEach(dayConnections) { conn in
                    let tint = Color(hex: conn.activity?.accentHex ?? "#7C9CFF")
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: conn.activity?.icon ?? "circle.fill")
                                .foregroundStyle(tint)
                            Text(conn.activity?.title ?? "Activity")
                                .font(.callout.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                configuringConnection = conn
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                            .buttonStyle(.borderless)
                            .help("Configure weekly activity")
                        }

                        ProgressView(value: conn.progress)
                            .tint(tint)

                        Text("\(conn.completedTaskCount)/\(conn.tasks.count) weekly tasks")
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)

                        ForEach(conn.sortedTasks) { task in
                            Button {
                                withAnimation(Theme.spring) {
                                    task.setCompleted(!task.completed)
                                    try? ctx.save()
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                        .foregroundStyle(task.completed ? tint : Theme.textDim)
                                        .padding(.top, 2)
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
                    .padding(10)
                    .background(Theme.bg.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.3)))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 220, alignment: .topLeading)
        .frame(minHeight: 340, alignment: .top)
        .card(tint: isToday ? .accentColor : .clear)
    }

    // MARK: - Canvas Geometry Helpers

    private func baseOffset(for conn: WeeklyActivity, index: Int, total: Int, size: CGSize) -> CGSize {
        if let x = conn.canvasX, let y = conn.canvasY {
            return CGSize(width: x, height: y)
        }
        let rx = max(250, min(size.width * 0.34, 380))
        let ry = max(165, min(size.height * 0.32, 230))
        let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(total, 1))
        return CGSize(width: cos(angle) * rx, height: sin(angle) * ry)
    }

    private func positionForConnection(_ conn: WeeklyActivity, index: Int, total: Int, center: CGPoint, size: CGSize) -> CGPoint {
        let base = baseOffset(for: conn, index: index, total: total, size: size)
        let drag = draggingOffsets[conn.id] ?? .zero
        return CGPoint(x: center.x + base.width + drag.width, y: center.y + base.height + drag.height)
    }

    private func socketPoint(from origin: CGPoint, toward target: CGPoint, halfWidth: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        if abs(dx) > abs(dy) * 0.7 {
            return CGPoint(x: origin.x + (dx >= 0 ? halfWidth : -halfWidth), y: origin.y)
        }
        return CGPoint(x: origin.x, y: origin.y + (dy >= 0 ? 58 : -58))
    }

    private func bezierPath(from start: CGPoint, to end: CGPoint) -> Path {
        Path { path in
            path.move(to: start)
            let dx = end.x - start.x
            let dy = end.y - start.y
            let horizontal = abs(dx) > abs(dy) * 0.7
            let c1 = horizontal
                ? CGPoint(x: start.x + dx * 0.45, y: start.y)
                : CGPoint(x: start.x, y: start.y + dy * 0.45)
            let c2 = horizontal
                ? CGPoint(x: end.x - dx * 0.45, y: end.y)
                : CGPoint(x: end.x, y: end.y - dy * 0.45)
            path.addCurve(to: end, control1: c1, control2: c2)
        }
    }

    private func midpoint(from start: CGPoint, to end: CGPoint) -> CGPoint {
        CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }

    // MARK: - Actions

    private func connect(_ activity: Activity, to plan: WeeklyPlan, openPopup: Bool) {
        if let existing = plan.connections.first(where: { $0.activity?.id == activity.id }) {
            if openPopup { configuringConnection = existing }
            return
        }
        let conn = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: [.monday, .wednesday, .friday])
        ctx.insert(conn)
        plan.connections.append(conn)
        plan.updatedAt = .now
        try? ctx.save()
        if openPopup {
            configuringConnection = conn
        }
    }

    private func launch(_ activity: Activity) {
        Task {
            let results = await ActivityRunner.launch(activity)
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
