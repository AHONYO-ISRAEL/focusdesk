import SwiftUI
import SwiftData

private struct DraftWeeklyTask: Identifiable {
    let id = UUID()
    var existing: WeeklyTask?
    var title: String
    var completed: Bool
    var source: TaskSource
    var externalID: String?
    var monthlyObjectiveID: UUID?
}

/// Popup for configuring a single activity-week connection: active days, shared weekly tasks, notes, and future Todoist import.
struct WeeklyActivityConfigSheet: View {
    let connection: WeeklyActivity
    var onEditActivity: ((Activity) -> Void)? = nil

    @Query(sort: \MonthlyObjective.createdAt, order: .reverse) private var allObjectives: [MonthlyObjective]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var selectedDays: Set<Weekday> = []
    @State private var tasks: [DraftWeeklyTask] = []
    @State private var newTaskTitle = ""
    @State private var notes = ""
    @State private var confirmDisconnect = false

    private var activity: Activity? { connection.activity }
    private var tint: Color { Color(hex: activity?.accentHex ?? "#7C9CFF") }
    private var plan: WeeklyPlan? { connection.weeklyPlan }

    private var draftProgress: Double {
        let valid = tasks.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !valid.isEmpty else { return 0 }
        return Double(valid.filter(\.completed).count) / Double(valid.count)
    }

    private var draftCompletedCount: Int {
        tasks.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.completed }.count
    }

    private var draftValidCount: Int {
        tasks.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerSection
                    activityInfoSection
                    weekdaySection
                    weeklyTasksSection
                    notesSection
                    todoistImportSection
                }
                .padding(24)
            }

            Divider().overlay(Theme.stroke)

            HStack {
                Button("Disconnect from week", role: .destructive) {
                    confirmDisconnect = true
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save configuration", action: save)
                    .buttonStyle(.borderedProminent)
                    .tint(tint)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(Theme.surface.opacity(0.6))
        }
        .background(Theme.bg)
        .textFieldStyle(.roundedBorder)
        .frame(width: 600, height: 720)
        .onAppear(perform: load)
        .confirmationDialog(
            "Disconnect \(activity?.title ?? "this activity") from this week?",
            isPresented: $confirmDisconnect,
            titleVisibility: .visible
        ) {
            Button("Disconnect from week", role: .destructive) {
                ctx.delete(connection)
                plan?.updatedAt = .now
                try? ctx.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The activity and its workspace will be preserved and remain available for other weeks.")
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Configure weekly activity")
                    .font(.title2.bold())
                if let plan {
                    Text("Week \(plan.weekNumber) · \(plan.dateRangeLabel)")
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                }
            }
            Spacer()
            ZStack {
                ProgressRing(value: draftProgress, color: tint, lineWidth: 5)
                Text("\(Int(draftProgress * 100))%")
                    .font(.caption.bold())
            }
            .frame(width: 50, height: 50)
        }
    }

    private var activityInfoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Activity").font(.headline)
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(tint.opacity(0.18))
                    Image(systemName: activity?.icon ?? "circle.fill")
                        .font(.title3)
                        .foregroundStyle(tint)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(activity?.title ?? "Removed activity")
                        .font(.headline)
                    HStack(spacing: 8) {
                        if let category = activity?.category, !category.isEmpty {
                            Text(category)
                                .font(.caption)
                                .foregroundStyle(Theme.textDim)
                        }
                        if let ws = activity?.workspace {
                            Label(ws.name, systemImage: "square.stack.3d.up.fill")
                                .font(.caption)
                                .foregroundStyle(tint.opacity(0.9))
                        }
                    }
                }
                Spacer()
                if let activity, let onEditActivity {
                    Button("Edit activity…") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            onEditActivity(activity)
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: tint)
    }

    private var weekdaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Active days").font(.headline)
                Spacer()
                HStack(spacing: 6) {
                    Button("Weekdays") {
                        selectedDays = [.monday, .tuesday, .wednesday, .thursday, .friday]
                    }.buttonStyle(.borderless).font(.caption)
                    Text("·").foregroundStyle(Theme.textDim)
                    Button("All") {
                        selectedDays = Set(Weekday.allCases)
                    }.buttonStyle(.borderless).font(.caption)
                    Text("·").foregroundStyle(Theme.textDim)
                    Button("Clear") {
                        selectedDays = []
                    }.buttonStyle(.borderless).font(.caption)
                }
            }
            Text("Tasks are shared across all selected days — never duplicated.")
                .font(.caption)
                .foregroundStyle(Theme.textDim)

            HStack(spacing: 8) {
                ForEach(Weekday.allCases) { day in
                    let isOn = selectedDays.contains(day)
                    Button {
                        withAnimation(Theme.spring) {
                            if isOn { selectedDays.remove(day) }
                            else { selectedDays.insert(day) }
                        }
                    } label: {
                        Text(day.shortLabel)
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isOn ? tint.opacity(0.28) : Theme.bg.opacity(0.6))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(isOn ? tint : Theme.stroke, lineWidth: isOn ? 1.5 : 1)
                            )
                            .foregroundStyle(isOn ? Color.white : Theme.textDim)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var weeklyTasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Weekly tasks").font(.headline)
                Spacer()
                Text("\(draftCompletedCount) / \(draftValidCount) completed")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            ProgressView(value: draftProgress)
                .tint(tint)

            if tasks.isEmpty {
                Text("No shared tasks yet. Add what you want to accomplish this week.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
                    .padding(.vertical, 4)
            }

            ForEach($tasks) { $task in
                HStack(spacing: 8) {
                    Button {
                        withAnimation(Theme.spring) { task.completed.toggle() }
                    } label: {
                        Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(task.completed ? tint : Theme.textDim)
                    }
                    .buttonStyle(.plain)

                    TextField("Task title", text: $task.title)
                        .opacity(task.completed ? 0.7 : 1)

                    if !allObjectives.isEmpty {
                        Picker("Objective", selection: $task.monthlyObjectiveID) {
                            Text("No objective").tag(UUID?.none)
                            ForEach(allObjectives) { obj in
                                Text(obj.title).tag(Optional(obj.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 135)
                    }

                    if task.source == .todoist {
                        Text("Todoist")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.red.opacity(0.2), in: Capsule())
                            .foregroundStyle(.red)
                    }

                    Button {
                        tasks.removeAll { $0.id == task.id }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Theme.textDim)
                    }
                    .buttonStyle(.borderless)
                    .help("Delete task")
                }
            }

            HStack {
                TextField("Add a shared weekly task…", text: $newTaskTitle)
                    .onSubmit(addTask)
                Button("Add", action: addTask)
                    .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes").font(.headline)
            TextEditor(text: $notes)
                .font(.callout)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 80, maxHeight: 140)
                .background(Theme.bg.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var todoistImportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Import tasks", systemImage: "square.and.arrow.down")
                    .font(.headline)
                Spacer()
                Text("COMING SOON")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.18), in: Capsule())
                    .foregroundStyle(.orange)
            }
            Text("Future Todoist integration: connect your account, select a project, import tasks into this activity-week connection with external IDs, and track completion.")
                .font(.caption)
                .foregroundStyle(Theme.textDim)
            HStack {
                Button("Connect Todoist") {}
                    .disabled(true)
                Spacer()
                Text("Manual planning works fully offline.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        selectedDays = connection.selectedDaysSet
        notes = connection.notes ?? ""
        tasks = connection.sortedTasks.map {
            DraftWeeklyTask(
                existing: $0,
                title: $0.title,
                completed: $0.completed,
                source: $0.source,
                externalID: $0.externalID,
                monthlyObjectiveID: $0.monthlyObjectiveID
            )
        }
    }

    private func addTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        tasks.append(DraftWeeklyTask(existing: nil, title: trimmed, completed: false, source: .manual, externalID: nil, monthlyObjectiveID: nil))
        newTaskTitle = ""
    }

    private func save() {
        connection.selectedDays = Array(selectedDays).sorted()
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        connection.updatedAt = .now
        connection.weeklyPlan?.updatedAt = .now

        let keptIDs = Set(tasks.compactMap { $0.existing?.id })
        for existing in Array(connection.tasks) where !keptIDs.contains(existing.id) {
            ctx.delete(existing)
        }

        for draft in tasks {
            let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedTitle.isEmpty else {
                if let existing = draft.existing { ctx.delete(existing) }
                continue
            }
            if let existing = draft.existing {
                existing.title = trimmedTitle
                existing.monthlyObjectiveID = draft.monthlyObjectiveID
                if existing.completed != draft.completed {
                    existing.setCompleted(draft.completed)
                }
                existing.updatedAt = .now
            } else {
                let task = WeeklyTask(
                    title: trimmedTitle,
                    completed: draft.completed,
                    source: draft.source,
                    externalID: draft.externalID
                )
                task.monthlyObjectiveID = draft.monthlyObjectiveID
                task.weeklyActivity = connection
                ctx.insert(task)
            }
        }

        try? ctx.save()
        dismiss()
    }
}

/// Sheet to connect an existing activity (or create a brand-new activity) to the active weekly plan.
struct ConnectActivitySheet: View {
    let plan: WeeklyPlan
    let unconnectedActivities: [Activity]
    var onConnect: (Activity) -> Void
    var onCreateNew: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect activity").font(.title2.bold())
                    Text("Week \(plan.weekNumber) · \(plan.dateRangeLabel)")
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                Button("New activity…", action: {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        onCreateNew()
                    }
                })
                .buttonStyle(.borderedProminent)
            }

            if unconnectedActivities.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.textDim)
                    Text("All existing activities are already connected to this week.")
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
                .card()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(unconnectedActivities) { activity in
                            let tint = Color(hex: activity.accentHex ?? "#7C9CFF")
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(tint.opacity(0.18))
                                    Image(systemName: activity.icon ?? "circle.fill")
                                        .foregroundStyle(tint)
                                }
                                .frame(width: 36, height: 36)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(activity.title).font(.headline)
                                    Text(activity.category ?? "Activity")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textDim)
                                }
                                Spacer()
                                Button("Connect") {
                                    onConnect(activity)
                                    dismiss()
                                }
                                .buttonStyle(.bordered)
                                .tint(tint)
                            }
                            .card(tint: tint)
                        }
                    }
                }
                .frame(maxHeight: 340)
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(Theme.bg)
    }
}
