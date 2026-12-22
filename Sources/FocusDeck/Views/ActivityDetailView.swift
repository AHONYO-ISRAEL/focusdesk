import SwiftUI
import SwiftData

struct ActivityDetailView: View {
    @Bindable var activity: Activity
    var back: () -> Void
    @Environment(\.modelContext) private var ctx
    @State private var newTask = ""
    @State private var results: [LaunchResult] = []
    @State private var editing = false
    @State private var configuringWeek = false

    private var tint: Color { Color(hex: activity.accentHex ?? "#7C9CFF") }
    private var currentConnection: WeeklyActivity? { activity.currentWeekConnection }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button(action: back) { Label("Home", systemImage: "chevron.left") }.buttonStyle(.plain).foregroundStyle(Theme.textDim)
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(activity.title).font(.system(size: 28, weight: .bold, design: .rounded))
                        Text(activity.weeklyObjective ?? "").foregroundStyle(Theme.textDim)
                    }
                    Spacer()
                    Button("Edit") { editing = true }.buttonStyle(.bordered).controlSize(.large)
                    if activity.timerMinutes > 0 {
                        Button { FocusTimer.shared.start(title: activity.title, minutes: activity.timerMinutes, hex: activity.accentHex ?? "#7C9CFF") } label: { Label("\(activity.timerMinutes) min", systemImage: "timer") }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                    Button { launch() } label: { Label("Launch workspace", systemImage: "play.fill").padding(.horizontal, 6) }
                        .buttonStyle(.borderedProminent).tint(tint).controlSize(.large).disabled(activity.workspace == nil)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Week \(Week.weekNumber(for: Week.start)) shared tasks").font(.headline)
                            if let conn = currentConnection {
                                Text(conn.selectedDays.isEmpty ? "No active days selected" : conn.selectedDays.map(\.shortLabel).joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                        Spacer()
                        if currentConnection != nil {
                            Button("Configure week…") { configuringWeek = true }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }

                    if let conn = currentConnection {
                        ProgressView(value: conn.progress).tint(tint)
                        ForEach(conn.sortedTasks) { t in
                            Toggle(isOn: Binding(get: { t.completed }, set: { v in
                                withAnimation(Theme.spring) {
                                    t.setCompleted(v)
                                    try? ctx.save()
                                }
                            })) { Text(t.title).strikethrough(t.completed) }
                        }
                        HStack {
                            TextField("Add a shared weekly task…", text: $newTask)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(addTask)
                            Button("Add", action: addTask)
                                .disabled(newTask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        if let notes = conn.notes, !notes.isEmpty {
                            Text(notes)
                                .font(.caption)
                                .foregroundStyle(Theme.textDim)
                                .padding(.top, 2)
                        }
                    } else {
                        Text("This activity isn't connected to the current week yet.")
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                        Button("Connect to Week \(Week.weekNumber(for: Week.start))") {
                            let plan = Week.ensurePlan(for: Week.start, in: ctx)
                            let conn = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: [.monday, .wednesday, .friday])
                            ctx.insert(conn)
                            plan.connections.append(conn)
                            plan.updatedAt = .now
                            try? ctx.save()
                            configuringWeek = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(tint)
                    }
                }.card(tint: tint)

                if let ws = activity.workspace {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(ws.name).font(.headline)
                        ForEach(ws.resources.sorted(by: { $0.sortOrder < $1.sortOrder })) { r in
                            HStack {
                                Image(systemName: r.type.symbol).foregroundStyle(tint).frame(width: 22)
                                Text(r.name)
                                Spacer()
                                if r.type != .note {
                                    Button("Open") { Task { results = [LaunchResult(name: r.name, error: await WorkspaceLauncher().open(r))] } }
                                        .buttonStyle(.borderless)
                                }
                            }
                        }
                        ForEach(results) { r in
                            Text(r.error.map { "⚠︎ \(r.name): \($0)" } ?? "✓ \(r.name)")
                                .font(.caption).foregroundStyle(r.error == nil ? .green : .orange)
                        }
                    }.card()
                }
            }.padding(28)
        }
        .sheet(isPresented: $editing) { ActivityEditor(activity: activity) }
        .sheet(isPresented: $configuringWeek) {
            if let conn = currentConnection {
                WeeklyActivityConfigSheet(connection: conn, onEditActivity: { _ in editing = true })
            }
        }
    }

    private func addTask() {
        let trimmed = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let conn = currentConnection else { return }
        let t = WeeklyTask(title: trimmed)
        t.weeklyActivity = conn
        ctx.insert(t)
        conn.updatedAt = .now
        conn.weeklyPlan?.updatedAt = .now
        try? ctx.save()
        newTask = ""
    }

    private func launch() {
        Task { results = await ActivityRunner.launch(activity) }
    }
}
