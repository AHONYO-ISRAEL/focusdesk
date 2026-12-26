import SwiftUI
import SwiftData

/// Global Command Palette (⌘K) for searching and launching activities, resources, sections, and quick actions.
struct CommandPaletteView: View {
    @Binding var isPresented: Bool
    var onNavigate: (Section) -> Void
    var onOpenActivity: (Activity) -> Void
    var onQuickCapture: () -> Void
    var onNewActivity: () -> Void
    var onOpenSettings: () -> Void

    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.modelContext) private var ctx
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private var matchedActivities: [Activity] {
        guard !trimmed.isEmpty else { return Array(activities.prefix(5)) }
        return activities.filter {
            $0.title.lowercased().contains(trimmed) ||
            ($0.category?.lowercased().contains(trimmed) ?? false)
        }
    }

    private var matchedResources: [(Activity, Resource)] {
        let all: [(Activity, Resource)] = activities.flatMap { a in
            (a.workspace?.resources ?? []).map { (a, $0) }
        }
        guard !trimmed.isEmpty else { return [] }
        return all.filter { $0.1.name.lowercased().contains(trimmed) }
    }

    private var matchedSections: [Section] {
        guard !trimmed.isEmpty else { return Section.allCases }
        return Section.allCases.filter { $0.rawValue.lowercased().contains(trimmed) }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { isPresented = false }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Color.accentColor)
                    TextField("Search activities, resources, sections…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($searchFocused)
                    Text("ESC")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(Theme.textDim)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)

                Divider().overlay(Theme.stroke)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !matchedActivities.isEmpty {
                            sectionHeader("Activities")
                            ForEach(matchedActivities) { activity in
                                let tint = Color(hex: activity.accentHex ?? Theme.primaryHex)
                                HStack(spacing: 10) {
                                    Image(systemName: activity.icon ?? "folder.fill")
                                        .foregroundStyle(tint)
                                        .frame(width: 22)
                                    Text(activity.title).font(.callout.weight(.medium))
                                    if let cat = activity.category {
                                        Text(cat).font(.caption2).foregroundStyle(Theme.textDim)
                                    }
                                    Spacer()
                                    Button("Open") {
                                        onOpenActivity(activity)
                                        isPresented = false
                                    }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                                    if activity.workspace != nil {
                                        Button("Launch") {
                                            isPresented = false
                                            Task {
                                                _ = await ActivityRunner.launch(activity, source: .free, modelContext: ctx)
                                            }
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                        .tint(tint)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Theme.surfaceElevated.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }

                        if !matchedResources.isEmpty {
                            sectionHeader("Workspace Resources")
                            ForEach(matchedResources, id: \.1.id) { activity, resource in
                                Button {
                                    isPresented = false
                                    if resource.type == .note {
                                        onOpenActivity(activity)
                                    } else {
                                        Task { _ = await WorkspaceLauncher().open(resource) }
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: resource.type.symbol)
                                            .foregroundStyle(Color(hex: activity.accentHex ?? Theme.primaryHex))
                                            .frame(width: 22)
                                        Text(resource.name).font(.callout)
                                        Spacer()
                                        Text(activity.title).font(.caption2).foregroundStyle(Theme.textDim)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.surfaceElevated.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !matchedSections.isEmpty {
                            sectionHeader("Navigate")
                            ForEach(matchedSections) { section in
                                Button {
                                    onNavigate(section)
                                    isPresented = false
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: section.symbol)
                                            .foregroundStyle(Theme.textDim)
                                            .frame(width: 22)
                                        Text(section.rawValue).font(.callout)
                                        Spacer()
                                        Image(systemName: "arrow.right")
                                            .font(.caption2)
                                            .foregroundStyle(Theme.textMuted)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        sectionHeader("Quick Actions")
                        HStack(spacing: 8) {
                            paletteChip("New activity", icon: "plus.circle") {
                                isPresented = false
                                onNewActivity()
                            }
                            paletteChip("Quick capture", icon: "square.and.pencil") {
                                isPresented = false
                                onQuickCapture()
                            }
                            paletteChip("Settings", icon: "gearshape") {
                                isPresented = false
                                onOpenSettings()
                            }
                        }
                    }
                    .padding(16)
                }
                .frame(maxHeight: 380)
            }
            .frame(width: 560)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.surface.opacity(0.96))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.accentColor.opacity(0.35)))
            )
            .shadow(color: .black.opacity(0.6), radius: 36, y: 18)
            .onExitCommand { isPresented = false }
        }
        .onAppear { searchFocused = true }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(Theme.textMuted)
    }

    private func paletteChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.accentColor.opacity(0.14), in: Capsule())
                .overlay(Capsule().stroke(Color.accentColor.opacity(0.28)))
        }
        .buttonStyle(.plain)
    }
}

/// Free activity launcher: launch any existing activity independently without altering the weekly plan.
struct FreeActivityLauncherSheet: View {
    var onLaunch: (Activity, Bool) -> Void
    var onOpenWorkspace: (Activity) -> Void

    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var trackSession = true

    private var filtered: [Activity] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return activities }
        return activities.filter {
            $0.title.lowercased().contains(q) ||
            ($0.category?.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start something else").font(.title3.bold())
                    Text("Launches freely without changing your weekly plan.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                Toggle("Track session", isOn: $trackSession)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            TextField("Filter activities…", text: $query)
                .textFieldStyle(.roundedBorder)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                    ForEach(filtered) { activity in
                        ActivityFolderTile(
                            activity: activity,
                            onOpen: {
                                dismiss()
                                onOpenWorkspace(activity)
                            },
                            onLaunch: {
                                dismiss()
                                onLaunch(activity, trackSession)
                            }
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 360)

            HStack {
                Spacer()
                Button("Close") { dismiss() }
            }
        }
        .padding(24)
        .frame(width: 620)
        .background(Theme.bg)
    }
}

/// Quick capture sheet to add a shared weekly task or a workspace note fast.
struct QuickCaptureSheet: View {
    enum CaptureKind: String, CaseIterable, Identifiable {
        case task = "Weekly task"
        case note = "Workspace note"
        var id: String { rawValue }
    }

    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var kind: CaptureKind = .task
    @State private var selectedActivity: Activity?
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Quick capture").font(.title3.bold())
            Picker("Type", selection: $kind) {
                ForEach(CaptureKind.allCases) { k in Text(k.rawValue).tag(k) }
            }
            .pickerStyle(.segmented)

            Picker("Activity", selection: $selectedActivity) {
                ForEach(activities) { a in Text(a.title).tag(Optional(a)) }
            }

            TextField(kind == .task ? "What needs to be done?" : "Quick note or reference…", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedActivity == nil)
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(Theme.bg)
        .onAppear {
            if selectedActivity == nil { selectedActivity = activities.first }
        }
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let activity = selectedActivity else { return }

        switch kind {
        case .task:
            let plan = Week.ensurePlan(for: Week.start, in: ctx)
            let conn = plan.connections.first(where: { $0.activity?.id == activity.id }) ?? {
                let c = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: [Weekday.today])
                ctx.insert(c)
                plan.connections.append(c)
                return c
            }()
            let task = WeeklyTask(title: trimmed)
            task.weeklyActivity = conn
            ctx.insert(task)
            conn.updatedAt = .now
            plan.updatedAt = .now
        case .note:
            let ws = activity.workspace ?? {
                let w = Workspace(name: activity.title)
                ctx.insert(w)
                activity.workspace = w
                return w
            }()
            let nextOrder = (ws.resources.map(\.sortOrder).max() ?? -1) + 1
            let note = Resource(type: .note, name: trimmed, notes: trimmed, sortOrder: nextOrder)
            note.workspace = ws
            ctx.insert(note)
            ws.resources.append(note)
            ws.updatedAt = .now
        }

        try? ctx.save()
        dismiss()
    }
}
