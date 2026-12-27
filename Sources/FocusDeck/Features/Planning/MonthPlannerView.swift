import SwiftData
import SwiftUI

struct ObjectivePlanningContext: Equatable, Identifiable {
    let id = UUID()
    let objectiveID: UUID
    let title: String
    let activityID: UUID?
    let suggestedWeekStart: Date
}

enum PlanningScope: String, CaseIterable, Identifiable {
    case month = "Month"
    case week = "Week"
    var id: String { rawValue }
}

/// Unified Planning section container switching between strategic `Month` view (default)
/// and execution-level `Week` planner, supporting objective-to-week handoff.
struct PlanningSectionView: View {
    var initialWeekStart: Date? = nil
    var onOpenActivity: (Activity) -> Void

    @State private var scope: PlanningScope = .month
    @State private var selectedWeekStart: Date?
    @State private var objectiveContext: ObjectivePlanningContext?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 2) {
                    ForEach(PlanningScope.allCases) { item in
                        Button {
                            withAnimation(Theme.spring) { scope = item }
                        } label: {
                            Text(item.rawValue)
                                .font(.callout.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(scope == item ? Color.accentColor.opacity(0.24) : .clear, in: Capsule())
                                .foregroundStyle(scope == item ? .white : Theme.textDim)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(Theme.surface.opacity(0.85), in: Capsule())
                .overlay(Capsule().stroke(Theme.stroke))

                Spacer()

                if scope == .week, let ctx = objectiveContext {
                    HStack(spacing: 8) {
                        Image(systemName: "target")
                            .foregroundStyle(Color.accentColor)
                        Text("Planning: \(ctx.title)")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Button {
                            objectiveContext = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(Color.accentColor.opacity(0.32)))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 4)

            Group {
                switch scope {
                case .month:
                    MonthPlannerView(
                        onPlanObjective: { context in
                            objectiveContext = context
                            selectedWeekStart = context.suggestedWeekStart
                            withAnimation(Theme.spring) { scope = .week }
                        },
                        onNavigateToWeek: { weekStart in
                            selectedWeekStart = weekStart
                            withAnimation(Theme.spring) { scope = .week }
                        },
                        onOpenActivity: onOpenActivity
                    )
                case .week:
                    WeekPlannerView(
                        initialWeekStart: selectedWeekStart ?? initialWeekStart,
                        objectiveContext: objectiveContext
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if let initialWeekStart {
                selectedWeekStart = initialWeekStart
                scope = .week
            }
        }
        .onChange(of: initialWeekStart) { _, newVal in
            if let newVal {
                selectedWeekStart = newVal
                withAnimation(Theme.spring) { scope = .week }
            }
        }
    }
}

struct MonthPlannerView: View {
    @Query(sort: \MonthlyPlan.year, order: .reverse) private var monthlyPlans: [MonthlyPlan]
    @Query(sort: \MonthlyReview.year, order: .reverse) private var reviews: [MonthlyReview]
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var weeklyPlans: [WeeklyPlan]
    @Query(sort: \WeeklyTask.createdAt) private var allWeeklyTasks: [WeeklyTask]
    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.modelContext) private var ctx

    var onPlanObjective: (ObjectivePlanningContext) -> Void
    var onNavigateToWeek: (Date) -> Void
    var onOpenActivity: (Activity) -> Void

    @State private var currentMonth: MonthKey = MonthKey.current()
    @State private var selectedDate: Date?
    @State private var editingIntention = false
    @State private var draftIntention = ""
    @State private var creatingObjective = false
    @State private var editingObjective: MonthlyObjective?
    @State private var creatingEvent = false
    @State private var editingEvent: MonthlyEvent?
    @State private var showReviewSheet = false

    private var activePlan: MonthlyPlan? {
        monthlyPlans.first { $0.year == currentMonth.year && $0.month == currentMonth.month }
    }

    private var activeReview: MonthlyReview? {
        reviews.first { $0.year == currentMonth.year && $0.month == currentMonth.month }
    }

    private var activitiesByID: [UUID: Activity] {
        Dictionary(uniqueKeysWithValues: activities.map { ($0.id, $0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                monthHeader

                if activePlan == nil {
                    emptyMonthBanner
                } else {
                    intentionCard
                }

                // Responsive layout: balanced split on wide windows, stacked on compact windows
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        objectivesCard
                            .frame(minWidth: 300, maxWidth: 360)
                        hybridCalendarCard
                            .frame(minWidth: 440, maxWidth: .infinity)
                    }
                    VStack(spacing: 16) {
                        objectivesCard
                        hybridCalendarCard
                    }
                }

                if let selectedDate {
                    dayDetailPanel(for: selectedDate)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 26)
        }
        .sheet(isPresented: $creatingObjective) {
            if let plan = activePlan {
                MonthlyObjectiveEditorSheet(plan: plan, objective: nil, activities: activities)
            }
        }
        .sheet(item: $editingObjective) { obj in
            if let plan = obj.monthlyPlan ?? activePlan {
                MonthlyObjectiveEditorSheet(
                    plan: plan,
                    objective: obj,
                    activities: activities,
                    onPlanInWeek: { ctxObj in
                        onPlanObjective(ctxObj)
                    }
                )
            }
        }
        .sheet(isPresented: $creatingEvent) {
            if let plan = activePlan {
                MonthlyEventEditorSheet(plan: plan, event: nil, defaultDate: selectedDate ?? currentMonth.startDate())
            }
        }
        .sheet(item: $editingEvent) { ev in
            if let plan = ev.monthlyPlan ?? activePlan {
                MonthlyEventEditorSheet(plan: plan, event: ev, defaultDate: ev.date)
            }
        }
        .sheet(isPresented: $showReviewSheet) {
            MonthlyReviewSheet(monthKey: currentMonth, existingReview: activeReview)
        }
    }

    // MARK: - Header

    private var monthHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(Theme.spring) {
                        currentMonth = currentMonth.shifted(byMonths: -1)
                        selectedDate = nil
                    }
                } label: {
                    Image(systemName: "chevron.left").frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous month")

                Text(currentMonth.label)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .frame(minWidth: 165)

                Button {
                    withAnimation(Theme.spring) {
                        currentMonth = currentMonth.shifted(byMonths: 1)
                        selectedDate = nil
                    }
                } label: {
                    Image(systemName: "chevron.right").frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next month")

                if !currentMonth.isCurrent() {
                    Button("This month") {
                        withAnimation(Theme.spring) {
                            currentMonth = MonthKey.current()
                            selectedDate = nil
                        }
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

            Spacer()

            if currentMonth.hasEnded() {
                Button {
                    showReviewSheet = true
                } label: {
                    Label(activeReview == nil ? "Review available" : "View review", systemImage: "sparkles")
                }
                .buttonStyle(.bordered)
                .tint(activeReview == nil ? Color.accentColor : Color(hex: "#5EEAD4"))
            }

            if activePlan != nil && !PlanningDateValidator.isPastMonth(currentMonth) {
                Button {
                    creatingEvent = true
                } label: {
                    Label("Event", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.bordered)

                Button {
                    creatingObjective = true
                } label: {
                    Label("Objective", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - Empty State (No Auto-Create)

    private var emptyMonthBanner: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.accentColor.opacity(0.18))
                Image(systemName: "moon.stars.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text("No monthly plan for \(currentMonth.label)")
                    .font(.headline)
                Text("Browse freely, or create a plan to set an intention, objectives, and calendar events.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            Spacer()

            if PlanningDateValidator.isPastMonth(currentMonth) {
                Text("Past month — history preserved")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textMuted)
            } else {
                Button("Create monthly plan") {
                    withAnimation(Theme.spring) {
                        _ = MonthlyPlanningService.createPlan(for: currentMonth, in: ctx)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .card(tint: .accentColor)
    }

    // MARK: - Monthly Intention (Qualitative Direction, Not a Task)

    private var intentionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("INTENTION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Color.accentColor)
                Spacer()
                if editingIntention {
                    Button("Cancel") { editingIntention = false }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    Button("Save") {
                        if let plan = activePlan {
                            let clean = draftIntention.trimmingCharacters(in: .whitespacesAndNewlines)
                            plan.intention = clean.isEmpty ? nil : clean
                            plan.updatedAt = .now
                            try? ctx.save()
                        }
                        editingIntention = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else {
                    Button(activePlan?.intention == nil ? "Set intention" : "Edit") {
                        draftIntention = activePlan?.intention ?? ""
                        editingIntention = true
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                }
            }

            if editingIntention {
                TextField("e.g. Build consistency.", text: $draftIntention)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        if let plan = activePlan {
                            let clean = draftIntention.trimmingCharacters(in: .whitespacesAndNewlines)
                            plan.intention = clean.isEmpty ? nil : clean
                            plan.updatedAt = .now
                            try? ctx.save()
                        }
                        editingIntention = false
                    }
            } else if let text = activePlan?.intention, !text.isEmpty {
                Text(text)
                    .font(.system(size: 19, weight: .medium, design: .rounded))
            } else {
                Text("Optional direction for the month — no checkbox, no score.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }
        }
        .card(tint: .accentColor)
    }

    // MARK: - Objectives List

    private var objectivesCard: some View {
        let objectives = activePlan?.sortedObjectives ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Objectives").font(.headline)
                Text("\(objectives.count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                    .foregroundStyle(Color.accentColor)
                Spacer()
                if activePlan != nil {
                    Button {
                        creatingObjective = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add objective")
                }
            }

            if activePlan == nil {
                Text("Create a monthly plan to add strategic objectives.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                    .padding(.vertical, 12)
            } else if objectives.isEmpty {
                VStack(spacing: 8) {
                    Text("No objectives yet")
                        .font(.callout.weight(.medium))
                    Text("Objectives stay optional and connect to weekly tasks only when you link them.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                        .multilineTextAlignment(.center)
                    Button("Add objective") { creatingObjective = true }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                VStack(spacing: 10) {
                    ForEach(objectives) { obj in
                        objectiveRow(obj)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    private func objectiveRow(_ obj: MonthlyObjective) -> some View {
        let act = obj.activityID.flatMap { activitiesByID[$0] }
        let tint = Color(hex: act?.accentHex ?? Theme.primaryHex)
        let prog = MonthlyPlanningService.progress(for: obj, allTasks: allWeeklyTasks)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Menu {
                    ForEach(ObjectiveStatus.allCases) { s in
                        Button {
                            obj.status = s
                            try? ctx.save()
                        } label: {
                            Label(s.label, systemImage: s.symbol)
                        }
                    }
                } label: {
                    Image(systemName: obj.status.symbol)
                        .foregroundStyle(obj.status == .completed ? .green : (obj.status == .cancelled ? Theme.textMuted : tint))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 20)
                .help("Change status (independent of linked task progress)")

                VStack(alignment: .leading, spacing: 2) {
                    Text(obj.title)
                        .font(.callout.weight(.semibold))
                        .strikethrough(obj.status == .cancelled)
                        .foregroundStyle(obj.status == .cancelled ? Theme.textDim : .primary)
                    HStack(spacing: 6) {
                        if let act {
                            Text(act.title).font(.caption2).foregroundStyle(tint)
                        }
                        if let target = obj.targetDate {
                            Text(target.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.caption2)
                                .foregroundStyle(Theme.textDim)
                        }
                        if let pri = obj.priority {
                            Text(pri.label)
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(Theme.textDim)
                        }
                    }
                }
                Spacer()
                Button("Edit") { editingObjective = obj }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                    .foregroundStyle(Theme.textDim)
            }

            HStack(spacing: 8) {
                if prog.isTracked {
                    ProgressView(value: prog.fraction).tint(tint)
                    Text("\(prog.percentage)% (\(prog.completed)/\(prog.total))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.textDim)
                } else {
                    Text("Not tracked")
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer()
                Button("Plan in week") {
                    onPlanObjective(
                        ObjectivePlanningContext(
                            objectiveID: obj.id,
                            title: obj.title,
                            activityID: obj.activityID,
                            suggestedWeekStart: Week.start(of: obj.targetDate ?? currentMonth.startDate())
                        )
                    )
                }
                .buttonStyle(.borderless)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
            }
        }
        .padding(11)
        .background(Theme.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.22)))
        .contentShape(Rectangle())
        .onTapGesture { editingObjective = obj }
    }

    // MARK: - Hybrid Calendar (3 Compact Layers)

    private var hybridCalendarCard: some View {
        let gridDates = currentMonth.calendarGridDates()
        let symbols = MonthKey.orderedWeekdaySymbols
        let cal = Calendar.current
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Calendar").font(.headline)
                Spacer()
                HStack(spacing: 10) {
                    legendDot(color: Color(hex: Theme.primaryHex), label: "Objective")
                    legendDot(color: Color(hex: "#22D3EE"), label: "Activity")
                    legendDot(color: Color(hex: "#FBBF24"), label: "Event")
                }
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(symbols, id: \.self) { sym in
                    Text(sym)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                        .frame(maxWidth: .infinity)
                }

                ForEach(gridDates, id: \.self) { date in
                    let inMonth = cal.component(.month, from: date) == currentMonth.month
                    let isToday = cal.isDateInToday(date)
                    let isSelected = selectedDate.map { cal.isDate($0, inSameDayAs: date) } ?? false
                    let hasObjective = !objectives(on: date).isEmpty
                    let activityColors = scheduledConnections(on: date).prefix(3).map {
                        Color(hex: $0.activity?.accentHex ?? "#22D3EE")
                    }
                    let hasEvent = !events(on: date).isEmpty

                    Button {
                        withAnimation(Theme.spring) {
                            selectedDate = date
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Text("\(cal.component(.day, from: date))")
                                .font(.system(size: 12, weight: isToday || isSelected ? .bold : .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(inMonth ? (isToday ? .white : .primary.opacity(0.9)) : Theme.textMuted.opacity(0.5))

                            HStack(spacing: 3) {
                                if hasObjective {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color(hex: Theme.primaryHex))
                                        .frame(width: 6, height: 6)
                                }
                                ForEach(Array(activityColors.enumerated()), id: \.offset) { _, color in
                                    Circle()
                                        .fill(color)
                                        .frame(width: 5, height: 5)
                                }
                                if hasEvent {
                                    Image(systemName: "diamond.fill")
                                        .font(.system(size: 5))
                                        .foregroundStyle(Color(hex: "#FBBF24"))
                                }
                            }
                            .frame(height: 8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.24) : (isToday ? Color.accentColor.opacity(0.12) : Theme.bg.opacity(inMonth ? 0.45 : 0.18)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.5) : Theme.stroke.opacity(inMonth ? 1 : 0.4)), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.caption2).foregroundStyle(Theme.textDim)
        }
    }

    // MARK: - Contextual Day Detail Panel

    private func dayDetailPanel(for date: Date) -> some View {
        let dayObjectives = objectives(on: date)
        let dayConns = scheduledConnections(on: date)
        let dayEvents = events(on: date)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.headline)
                    Text("Week \(Week.weekNumber(for: date))")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                Button("Open week") {
                    onNavigateToWeek(Week.start(of: date))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if activePlan != nil {
                    Button("Add event") {
                        creatingEvent = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    withAnimation(Theme.spring) { selectedDate = nil }
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.textDim)
            }

            if dayObjectives.isEmpty && dayConns.isEmpty && dayEvents.isEmpty {
                Text("Nothing scheduled on this day.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            } else {
                if !dayObjectives.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OBJECTIVE TARGET DATES").font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(Theme.textMuted)
                        ForEach(dayObjectives) { obj in
                            HStack {
                                Image(systemName: obj.status.symbol).foregroundStyle(Color(hex: Theme.primaryHex))
                                Text(obj.title).font(.callout)
                                Spacer()
                                Button("View") { editingObjective = obj }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                            }
                        }
                    }
                }

                if !dayConns.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("SCHEDULED ACTIVITIES").font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(Theme.textMuted)
                        ForEach(dayConns) { conn in
                            if let act = conn.activity {
                                let tint = Color(hex: act.accentHex ?? Theme.primaryHex)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Image(systemName: act.icon ?? "folder.fill").foregroundStyle(tint)
                                        Text(act.title).font(.callout.weight(.semibold))
                                        Spacer()
                                        Button("Open") { onOpenActivity(act) }
                                            .buttonStyle(.borderless)
                                            .font(.caption)
                                    }
                                    ForEach(conn.sortedTasks.prefix(3)) { task in
                                        HStack(spacing: 6) {
                                            Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                                .font(.caption2)
                                                .foregroundStyle(task.completed ? tint : Theme.textDim)
                                            Text(task.title).font(.caption).strikethrough(task.completed)
                                        }
                                        .padding(.leading, 18)
                                    }
                                }
                            }
                        }
                    }
                }

                if !dayEvents.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("EVENTS").font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(Theme.textMuted)
                        ForEach(dayEvents) { ev in
                            HStack {
                                Circle().fill(Color(hex: ev.colorHex ?? "#FBBF24")).frame(width: 7, height: 7)
                                Text(ev.title).font(.callout)
                                if !ev.isAllDay, let st = ev.startTime {
                                    Text(st.formatted(.dateTime.hour().minute()))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textDim)
                                }
                                Spacer()
                                Button("Edit") { editingEvent = ev }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
        }
        .card(tint: .accentColor)
    }

    // MARK: - Day Lookup Helpers

    private func objectives(on date: Date) -> [MonthlyObjective] {
        let cal = Calendar.current
        return (activePlan?.sortedObjectives ?? []).filter { obj in
            guard let target = obj.targetDate else { return false }
            return cal.isDate(target, inSameDayAs: date)
        }
    }

    private func events(on date: Date) -> [MonthlyEvent] {
        let cal = Calendar.current
        return (activePlan?.sortedEvents ?? []).filter { cal.isDate($0.date, inSameDayAs: date) }
    }

    private func scheduledConnections(on date: Date) -> [WeeklyActivity] {
        let weekStart = Week.start(of: date)
        let weekdayIdx = (Week.calendar.component(.weekday, from: date) + 5) % 7
        guard let weekday = Weekday.from(index: weekdayIdx),
              let plan = weeklyPlans.first(where: { Week.isSameWeek($0.weekStart, weekStart) })
        else { return [] }
        return plan.connections(on: weekday)
    }
}
