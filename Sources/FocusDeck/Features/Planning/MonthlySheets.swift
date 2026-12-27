import SwiftData
import SwiftUI

struct MonthlyObjectiveEditorSheet: View {
    let plan: MonthlyPlan
    var objective: MonthlyObjective?
    let activities: [Activity]
    var onPlanInWeek: ((ObjectivePlanningContext) -> Void)? = nil

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var title = ""
    @State private var descriptionText = ""
    @State private var activityID: UUID?
    @State private var hasTargetDate = false
    @State private var targetDate = Date()
    @State private var priority: ObjectivePriority?
    @State private var status: ObjectiveStatus = .notStarted
    @State private var confirmDelete = false
    @State private var validationError: String?

    private var currentMonthKey: MonthKey { MonthKey(year: plan.year, month: plan.month) }
    private var isNew: Bool { objective == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(objective == nil ? "New objective" : "Edit objective")
                .font(.title2.bold())

            TextField("Title", text: $title)
            TextField("Description (optional)", text: $descriptionText)

            Picker("Activity (optional)", selection: $activityID) {
                Text("None").tag(UUID?.none)
                ForEach(activities) { a in
                    Text(a.title).tag(Optional(a.id))
                }
            }

            HStack(spacing: 12) {
                Picker("Priority", selection: $priority) {
                    Text("None").tag(ObjectivePriority?.none)
                    ForEach(ObjectivePriority.allCases) { p in
                        Text(p.label).tag(Optional(p))
                    }
                }
                Picker("Status", selection: $status) {
                    ForEach(ObjectiveStatus.allCases) { s in
                        Text(s.label).tag(s)
                    }
                }
            }

            Toggle("Target date", isOn: $hasTargetDate)
            if hasTargetDate {
                if isNew {
                    DatePicker(
                        "Target date",
                        selection: $targetDate,
                        in: PlanningDateValidator.startOfToday()...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .onChange(of: targetDate) { _, newVal in
                        validationError = PlanningDateValidator.validateDateOnly(newVal)?.errorDescription
                    }
                    Text("Past dates are disabled. Target dates are deadlines in \(PlanningDateValidator.currentTimeZoneAbbreviation).")
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                } else {
                    DatePicker("Target date", selection: $targetDate, displayedComponents: .date)
                        .labelsHidden()
                }
            }

            if let validationError {
                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let objective {
                HStack(spacing: 10) {
                    Button("Plan this objective") {
                        let ctxObj = ObjectivePlanningContext(
                            objectiveID: objective.id,
                            title: objective.title,
                            activityID: objective.activityID,
                            suggestedWeekStart: Week.start(of: objective.targetDate ?? currentMonthKey.startDate())
                        )
                        dismiss()
                        onPlanInWeek?(ctxObj)
                    }
                    .buttonStyle(.bordered)

                    Button("Carry forward to next month") {
                        let nextMonth = currentMonthKey.shifted(byMonths: 1)
                        _ = MonthlyPlanningService.carryForward(objective, to: nextMonth, in: ctx)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
            }

            Spacer()

            HStack {
                if objective != nil {
                    Button("Delete", role: .destructive) { confirmDelete = true }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 500, height: 420)
        .background(Theme.bg)
        .onAppear(perform: load)
        .confirmationDialog(
            "Delete this objective?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete objective", role: .destructive) {
                if let objective {
                    MonthlyPlanningService.deleteObjective(objective, in: ctx)
                }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Linked weekly tasks will be kept and simply unlinked from this objective.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let objective else {
            targetDate = currentMonthKey.startDate()
            return
        }
        title = objective.title
        descriptionText = objective.objectiveDescription ?? ""
        activityID = objective.activityID
        if let d = objective.targetDate {
            hasTargetDate = true
            targetDate = d
        } else {
            hasTargetDate = false
            targetDate = currentMonthKey.startDate()
        }
        priority = objective.priority
        status = objective.status
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        if isNew && hasTargetDate,
           let err = PlanningDateValidator.validateDateOnly(targetDate) {
            validationError = err.errorDescription
            return
        }
        validationError = nil
        let cleanDesc = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let objective {
            objective.title = cleanTitle
            objective.objectiveDescription = cleanDesc.isEmpty ? nil : cleanDesc
            objective.activityID = activityID
            objective.targetDate = hasTargetDate ? targetDate : nil
            objective.priority = priority
            objective.status = status
            objective.updatedAt = .now
        } else {
            let nextOrder = (plan.objectives.map(\.displayOrder).max() ?? -1) + 1
            let obj = MonthlyObjective(
                monthlyPlan: plan,
                title: cleanTitle,
                description: cleanDesc.isEmpty ? nil : cleanDesc,
                status: status,
                priority: priority,
                targetDate: hasTargetDate ? targetDate : nil,
                activityID: activityID,
                displayOrder: nextOrder
            )
            ctx.insert(obj)
            plan.objectives.append(obj)
        }
        plan.updatedAt = .now
        try? ctx.save()
        dismiss()
    }
}

struct MonthlyEventEditorSheet: View {
    let plan: MonthlyPlan
    var event: MonthlyEvent?
    var defaultDate: Date

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var title = ""
    @State private var descriptionText = ""
    @State private var date = Date()
    @State private var isAllDay = true
    @State private var startTime = Date()
    @State private var endTime = Date()
    @State private var colorHex = "#FBBF24"
    @State private var validationError: String?

    private var isNew: Bool { event == nil }
    private let palette = ["#FBBF24", "#A78BFA", "#22D3EE", "#5EEAD4", "#F472B6", "#F87171"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(event == nil ? "New event" : "Edit event")
                .font(.title2.bold())

            TextField("Event title", text: $title)
            TextField("Description (optional)", text: $descriptionText)

            if isNew {
                DatePicker("Date", selection: $date, in: PlanningDateValidator.startOfToday()..., displayedComponents: .date)
                    .onChange(of: date) { _, _ in revalidate() }
            } else {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .onChange(of: date) { _, _ in revalidate() }
            }
            Toggle("All day", isOn: $isAllDay)
                .onChange(of: isAllDay) { _, _ in revalidate() }
            if !isAllDay {
                HStack(spacing: 12) {
                    DatePicker("Start", selection: $startTime, displayedComponents: .hourAndMinute)
                        .onChange(of: startTime) { _, _ in revalidate() }
                    DatePicker("End", selection: $endTime, displayedComponents: .hourAndMinute)
                        .onChange(of: endTime) { _, _ in revalidate() }
                }
                Text("Timezone: \(PlanningDateValidator.currentTimeZoneAbbreviation) · \(PlanningDateValidator.currentDayGuidance)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textMuted)
            } else if isNew {
                Text("Past dates are disabled. Today and future dates are available.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textMuted)
            }

            if let validationError {
                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 10) {
                ForEach(palette, id: \.self) { hex in
                    Circle().fill(Color(hex: hex)).frame(width: 22, height: 22)
                        .overlay(Circle().stroke(.white, lineWidth: colorHex == hex ? 2 : 0))
                        .onTapGesture { colorHex = hex }
                }
            }

            Spacer()

            HStack {
                if let event {
                    Button("Delete", role: .destructive) {
                        ctx.delete(event)
                        plan.updatedAt = .now
                        try? ctx.save()
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 440, height: 360)
        .background(Theme.bg)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let event {
            title = event.title
            descriptionText = event.eventDescription ?? ""
            date = event.date
            isAllDay = event.isAllDay
            startTime = event.startTime ?? event.date
            endTime = event.endTime ?? event.date.addingTimeInterval(3600)
            colorHex = event.colorHex ?? "#FBBF24"
        } else {
            date = defaultDate
            startTime = defaultDate
            endTime = defaultDate.addingTimeInterval(3600)
        }
    }

    private func revalidate() {
        guard isNew else {
            validationError = nil
            return
        }
        if isAllDay {
            validationError = PlanningDateValidator.validateDateOnly(date)?.errorDescription
        } else {
            let start = PlanningDateValidator.combining(day: date, time: startTime)
            let end = PlanningDateValidator.combining(day: date, time: endTime)
            validationError = PlanningDateValidator.validateTimedRange(start: start, end: end)?.errorDescription
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        if isNew {
            revalidate()
            if validationError != nil { return }
        }
        let cleanDesc = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let event {
            event.title = cleanTitle
            event.eventDescription = cleanDesc.isEmpty ? nil : cleanDesc
            event.date = date
            event.isAllDay = isAllDay
            event.startTime = isAllDay ? nil : startTime
            event.endTime = isAllDay ? nil : endTime
            event.colorHex = colorHex
            event.updatedAt = .now
        } else {
            let ev = MonthlyEvent(
                monthlyPlan: plan,
                title: cleanTitle,
                description: cleanDesc.isEmpty ? nil : cleanDesc,
                date: date,
                startTime: isAllDay ? nil : startTime,
                endTime: isAllDay ? nil : endTime,
                isAllDay: isAllDay,
                colorHex: colorHex
            )
            ctx.insert(ev)
            plan.events.append(ev)
        }
        plan.updatedAt = .now
        try? ctx.save()
        dismiss()
    }
}

struct MonthlyReviewSheet: View {
    let monthKey: MonthKey
    var existingReview: MonthlyReview?

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var snapshot: MonthlyReviewSnapshot?
    @State private var accomplishments = ""
    @State private var challenges = ""
    @State private var carryForward = ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Monthly Review").font(.title2.bold())
                            Text(monthKey.label).font(.callout).foregroundStyle(Theme.textDim)
                        }
                        Spacer()
                        if existingReview != nil {
                            Button("Regenerate recap") {
                                snapshot = MonthlyPlanningService.generateSnapshot(for: monthKey, in: ctx)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    if let s = snapshot {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            metricCard("Objectives done", "\(s.completedObjectives)/\(s.totalObjectives)", color: Color(hex: Theme.primaryHex))
                            metricCard("Tasks completed", "\(s.weeklyTasksCompleted)", color: Color(hex: "#22D3EE"))
                            metricCard("Sessions recorded", "\(s.sessionsRecorded)", color: Color(hex: "#5EEAD4"))
                        }

                        if !s.objectiveProgress.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Objectives snapshot").font(.headline)
                                ForEach(s.objectiveProgress) { item in
                                    HStack {
                                        Text(item.title).font(.callout)
                                        Spacer()
                                        Text(item.totalTasks > 0 ? "\(item.completedTasks)/\(item.totalTasks) linked tasks" : "Not tracked")
                                            .font(.caption)
                                            .foregroundStyle(Theme.textDim)
                                    }
                                }
                            }
                            .card()
                        }

                        if !s.activityDistribution.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Activities worked on").font(.headline)
                                ForEach(s.activityDistribution) { item in
                                    HStack {
                                        Circle().fill(Color(hex: item.accentHex)).frame(width: 8, height: 8)
                                        Text(item.title).font(.callout)
                                        Spacer()
                                        Text("\(item.completedTasksCount) tasks · \(item.sessionsCount) sessions")
                                            .font(.caption)
                                            .foregroundStyle(Theme.textDim)
                                    }
                                }
                            }
                            .card()
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Optional reflection").font(.headline)
                        reflectionField("Accomplishments", text: $accomplishments)
                        reflectionField("Challenges", text: $challenges)
                        reflectionField("Carry forward", text: $carryForward)
                    }
                    .card()
                }
                .padding(24)
            }

            Divider().overlay(Theme.stroke)

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                Button("Save review to History", action: save)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .frame(width: 600, height: 640)
        .background(Theme.bg)
        .onAppear(perform: load)
    }

    private func metricCard(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: color, padding: 12)
    }

    private func reflectionField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
            TextEditor(text: text)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 64)
                .background(Theme.bg.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let existingReview {
            accomplishments = existingReview.accomplishments ?? ""
            challenges = existingReview.challenges ?? ""
            carryForward = existingReview.carryForward ?? ""
            snapshot = MonthlyPlanningService.decodeSnapshot(existingReview.snapshotData)
                ?? MonthlyPlanningService.generateSnapshot(for: monthKey, in: ctx)
        } else {
            snapshot = MonthlyPlanningService.generateSnapshot(for: monthKey, in: ctx)
        }
    }

    private func save() {
        let snap = snapshot ?? MonthlyPlanningService.generateSnapshot(for: monthKey, in: ctx)
        let data = MonthlyPlanningService.encodeSnapshot(snap)
        let acc = accomplishments.trimmingCharacters(in: .whitespacesAndNewlines)
        let ch = challenges.trimmingCharacters(in: .whitespacesAndNewlines)
        let cf = carryForward.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existingReview {
            existingReview.accomplishments = acc.isEmpty ? nil : acc
            existingReview.challenges = ch.isEmpty ? nil : ch
            existingReview.carryForward = cf.isEmpty ? nil : cf
            existingReview.snapshotData = data
            existingReview.generatedAt = .now
            existingReview.version += 1
        } else {
            let rev = MonthlyReview(
                year: monthKey.year,
                month: monthKey.month,
                accomplishments: acc.isEmpty ? nil : acc,
                challenges: ch.isEmpty ? nil : ch,
                carryForward: cf.isEmpty ? nil : cf,
                snapshotData: data,
                version: 1
            )
            ctx.insert(rev)
        }
        try? ctx.save()
        dismiss()
    }
}
