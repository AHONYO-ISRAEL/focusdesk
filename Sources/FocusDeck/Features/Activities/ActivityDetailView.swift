import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ActivityDetailView: View {
    @Bindable var activity: Activity
    var backLabel: String = "Back"
    var back: () -> Void
    @Environment(\.modelContext) private var ctx

    @State private var newTask = ""
    @State private var results: [LaunchResult] = []
    @State private var editing = false
    @State private var configuringWeek = false
    @State private var editingResource: Resource?
    @State private var addingResourceType: ResourceType?
    @State private var editingWorkspace = false
    @State private var confirmDeleteActivity = false
    @State private var isLaunching = false
    @State private var cancelLaunch = false
    @State private var draggingResourceID: UUID?

    private var tint: Color { Color(hex: activity.accentHex ?? Theme.primaryHex) }
    private var currentConnection: WeeklyActivity? { activity.currentWeekConnection }
    private var sortedResources: [Resource] {
        (activity.workspace?.resources ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Button(action: back) {
                    Label(backLabel, systemImage: "chevron.left")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textDim)

                // Workspace Header
                HStack(spacing: 16) {
                    ZStack {
                        FolderSilhouette(tabHeight: 8, cornerRadius: 12)
                            .fill(LinearGradient(colors: [tint.opacity(0.4), tint.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(FolderSilhouette(tabHeight: 8, cornerRadius: 12).stroke(tint.opacity(0.6)))
                        Image(systemName: activity.icon ?? "folder.fill")
                            .font(.title2)
                            .foregroundStyle(tint)
                            .padding(.top, 6)
                    }
                    .frame(width: 60, height: 54)
                    .shadow(color: tint.opacity(0.3), radius: 14)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(activity.title)
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                            if let cat = activity.category, !cat.isEmpty {
                                Text(cat)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(tint.opacity(0.18), in: Capsule())
                                    .foregroundStyle(tint)
                            }
                        }
                        if let desc = activity.weeklyObjective, !desc.isEmpty {
                            Text(desc)
                                .font(.callout)
                                .foregroundStyle(Theme.textDim)
                        }
                    }

                    Spacer()

                    Button {
                        activity.isPinned.toggle()
                        try? ctx.save()
                    } label: {
                        Image(systemName: activity.isPinned ? "pin.fill" : "pin")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityLabel(activity.isPinned ? "Unpin" : "Pin")

                    Button("Edit") { editing = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                    if activity.timerMinutes > 0 {
                        Button {
                            let s = ActivitySession(activity: activity, source: currentConnection == nil ? .free : .scheduled, weeklyActivityID: currentConnection?.id)
                            ctx.insert(s)
                            try? ctx.save()
                            FocusTimer.shared.start(title: activity.title, minutes: activity.timerMinutes, hex: activity.accentHex ?? Theme.primaryHex, session: s)
                        } label: {
                            Label("\(activity.timerMinutes)m", systemImage: "timer")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    if isLaunching {
                        Button {
                            cancelLaunch = true
                        } label: {
                            Label("Stop", systemImage: "stop.fill").padding(.horizontal, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.large)
                    } else {
                        Button { launchAll() } label: {
                            Label("Launch all", systemImage: "play.fill").padding(.horizontal, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(tint)
                        .controlSize(.large)
                        .disabled(sortedResources.filter { $0.type != .note }.isEmpty)
                    }

                    Menu {
                        Button("Start free session") {
                            let s = ActivitySession(activity: activity, source: .free)
                            ctx.insert(s)
                            try? ctx.save()
                            FocusTimer.shared.start(title: activity.title, minutes: max(15, activity.timerMinutes), hex: activity.accentHex ?? Theme.primaryHex, session: s)
                        }
                        Button("Rename workspace…") { editingWorkspace = true }
                        Divider()
                        Button("Delete activity", role: .destructive) {
                            confirmDeleteActivity = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 28)
                }

                // Workspace Resource Management
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Workspace resources").font(.headline)
                        Text("\(sortedResources.count)")
                            .font(.caption.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(tint.opacity(0.18), in: Capsule())
                            .foregroundStyle(tint)
                        Spacer()
                        Menu {
                            Button { pickApp() } label: { Label("Application…", systemImage: ResourceType.application.symbol) }
                            Button { pickPath(folder: true) } label: { Label("Folder…", systemImage: ResourceType.folder.symbol) }
                            Button { pickPath(folder: false) } label: { Label("File…", systemImage: ResourceType.file.symbol) }
                            Button { pickTerminalDir() } label: { Label("Terminal folder…", systemImage: ResourceType.terminalProfile.symbol) }
                            Divider()
                            Button { addingResourceType = .website } label: { Label("Website…", systemImage: ResourceType.website.symbol) }
                            Button { addingResourceType = .note } label: { Label("Note…", systemImage: ResourceType.note.symbol) }
                            Button { addingResourceType = .shortcut } label: { Label("Shortcut…", systemImage: ResourceType.shortcut.symbol) }
                        } label: {
                            Label("Add resource", systemImage: "plus")
                        }
                        .menuStyle(.borderedButton)
                    }

                    if sortedResources.isEmpty {
                        Text("Add applications, folders, files, websites, terminal directories, notes, or shortcuts to launch together.")
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                            .padding(.vertical, 8)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                            ForEach(Array(sortedResources.enumerated()), id: \.element.id) { index, resource in
                                resourceTile(resource, index: index, total: sortedResources.count)
                                    .onDrag {
                                        draggingResourceID = resource.id
                                        return NSItemProvider(object: resource.id.uuidString as NSString)
                                    }
                                    .onDrop(of: [UTType.text], isTargeted: nil) { _ in
                                        guard let dragged = draggingResourceID,
                                              dragged != resource.id,
                                              let from = sortedResources.firstIndex(where: { $0.id == dragged }),
                                              let to = sortedResources.firstIndex(where: { $0.id == resource.id })
                                        else { return false }
                                        withAnimation(Theme.spring) {
                                            moveResource(from, to: to)
                                        }
                                        draggingResourceID = nil
                                        return true
                                    }
                            }
                        }
                    }

                    if !results.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(results) { r in
                                Text(r.error.map { "⚠︎ \(r.name): \($0)" } ?? "✓ \(r.name)")
                                    .font(.caption)
                                    .foregroundStyle(r.error == nil ? .green : .orange)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .card()

                // Compact Weekly Progress Panel
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Week \(Week.weekNumber(for: Week.start)) progress").font(.headline)
                            if let conn = currentConnection {
                                Text(conn.selectedDays.isEmpty ? "No active days selected" : conn.selectedDays.map(\.shortLabel).joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                        Spacer()
                        if !activity.sessions.isEmpty {
                            Text("\(activity.sessions.count) sessions")
                                .font(.caption)
                                .foregroundStyle(Theme.textDim)
                        }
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
                    } else {
                        HStack {
                            Text("Not scheduled this week. You can still launch freely anytime.")
                                .font(.callout)
                                .foregroundStyle(Theme.textDim)
                            Spacer()
                            Button("Connect to W\(Week.weekNumber(for: Week.start))") {
                                let plan = Week.ensurePlan(for: Week.start, in: ctx)
                                let conn = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: [.monday, .wednesday, .friday])
                                ctx.insert(conn)
                                plan.connections.append(conn)
                                plan.updatedAt = .now
                                try? ctx.save()
                                configuringWeek = true
                            }
                            .buttonStyle(.bordered)
                            .tint(tint)
                        }
                    }
                }
                .card(tint: tint)
            }
            .padding(26)
        }
        .sheet(isPresented: $editing) { ActivityEditor(activity: activity) }
        .sheet(isPresented: $configuringWeek) {
            if let conn = currentConnection {
                WeeklyActivityConfigSheet(connection: conn, onEditActivity: { _ in editing = true })
            }
        }
        .sheet(item: $editingResource) { res in
            ResourceEditorSheet(resource: res, tint: tint)
        }
        .sheet(isPresented: Binding(get: { addingResourceType != nil }, set: { if !$0 { addingResourceType = nil } })) {
            if let type = addingResourceType {
                AddTextResourceSheet(type: type, tint: tint) { name, url, notes in
                    let ws = ensureWorkspace()
                    let r = Resource(type: type, name: name, url: url, notes: notes, sortOrder: nextSortOrder(in: ws))
                    r.workspace = ws
                    ctx.insert(r)
                    ws.resources.append(r)
                    ws.updatedAt = .now
                    try? ctx.save()
                }
            }
        }
        .sheet(isPresented: $editingWorkspace) {
            WorkspaceMetaEditorSheet(workspace: ensureWorkspace(), tint: tint)
        }
        .confirmationDialog(
            "Delete \(activity.title)?",
            isPresented: $confirmDeleteActivity,
            titleVisibility: .visible
        ) {
            Button("Delete activity", role: .destructive) {
                if let ws = activity.workspace { ctx.delete(ws) }
                ctx.delete(activity)
                try? ctx.save()
                back()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The activity and its workspace resources will be removed. Historical sessions and weekly plans are kept.")
        }
    }

    private func resourceTile(_ resource: Resource, index: Int, total: Int) -> some View {
        let availability = WorkspaceLauncher().availability(of: resource)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tint.opacity(0.18))
                    Image(systemName: resource.type.symbol)
                        .foregroundStyle(tint)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 1) {
                    Text(resource.name)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(resource.type.label)
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)
                        switch availability {
                        case .available:
                            Circle().fill(.green.opacity(0.85)).frame(width: 5, height: 5)
                        case .unavailable(let reason):
                            Label(reason, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        case .informational:
                            EmptyView()
                        }
                    }
                }
                Spacer()
                if resource.type != .note {
                    Button {
                        Task {
                            let err = await WorkspaceLauncher().open(resource)
                            results = [LaunchResult(name: resource.name, error: err)]
                        }
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                    .buttonStyle(.borderless)
                    .help("Open resource")
                }
            }

            if let detail = resource.notes ?? resource.url ?? resource.path, !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Button("Edit") { editingResource = resource }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                Spacer()
                if index > 0 {
                    Button { moveResource(index, to: index - 1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .accessibilityLabel("Move earlier")
                }
                if index < total - 1 {
                    Button { moveResource(index, to: index + 1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .accessibilityLabel("Move later")
                }
                Button(role: .destructive) {
                    ctx.delete(resource)
                    activity.workspace?.updatedAt = .now
                    try? ctx.save()
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Theme.textDim)
                }
                .buttonStyle(.borderless)
                .font(.caption2)
                .accessibilityLabel("Remove resource")
            }
        }
        .padding(12)
        .background(Theme.bg.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.stroke))
    }

    private func ensureWorkspace() -> Workspace {
        if let ws = activity.workspace { return ws }
        let ws = Workspace(name: activity.title)
        ctx.insert(ws)
        activity.workspace = ws
        return ws
    }

    private func nextSortOrder(in ws: Workspace) -> Int {
        (ws.resources.map(\.sortOrder).max() ?? -1) + 1
    }

    private func moveResource(_ from: Int, to: Int) {
        var list = sortedResources
        let item = list.remove(at: from)
        list.insert(item, at: to)
        for (i, r) in list.enumerated() { r.sortOrder = i }
        activity.workspace?.updatedAt = .now
        try? ctx.save()
    }

    private func pickApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        guard p.runModal() == .OK, let u = p.url else { return }
        let ws = ensureWorkspace()
        let r = Resource(
            type: .application,
            name: u.deletingPathExtension().lastPathComponent,
            bundleID: Bundle(url: u)?.bundleIdentifier,
            sortOrder: nextSortOrder(in: ws)
        )
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        ws.updatedAt = .now
        try? ctx.save()
    }

    private func pickPath(folder: Bool) {
        let p = NSOpenPanel()
        p.canChooseDirectories = folder
        p.canChooseFiles = !folder
        guard p.runModal() == .OK, let u = p.url else { return }
        let ws = ensureWorkspace()
        let r = Resource(
            type: folder ? .folder : .file,
            name: u.lastPathComponent,
            path: u.path,
            sortOrder: nextSortOrder(in: ws)
        )
        r.securityScopedBookmark = try? u.bookmarkData(options: .withSecurityScope)
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        ws.updatedAt = .now
        try? ctx.save()
    }

    private func pickTerminalDir() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        guard p.runModal() == .OK, let u = p.url else { return }
        let ws = ensureWorkspace()
        let r = Resource(
            type: .terminalProfile,
            name: "Terminal · \(u.lastPathComponent)",
            path: u.path,
            sortOrder: nextSortOrder(in: ws)
        )
        r.securityScopedBookmark = try? u.bookmarkData(options: .withSecurityScope)
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        ws.updatedAt = .now
        try? ctx.save()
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

    private func launchAll() {
        cancelLaunch = false
        isLaunching = true
        Task {
            guard let ws = activity.workspace else {
                isLaunching = false
                return
            }
            let launcher = WorkspaceLauncher()
            let launchResults = await launcher.launch(
                ws,
                onNewDesktop: DesktopManager.launchInNewDesktop,
                shouldCancel: { cancelLaunch }
            )
            results = launchResults
            let desktopFailed = launchResults.contains { $0.name == "New desktop" && $0.error != nil }
            if !desktopFailed && !cancelLaunch {
                activity.lastOpenedAt = .now
                let s = ActivitySession(
                    activity: activity,
                    source: currentConnection == nil ? .free : .scheduled,
                    weeklyActivityID: currentConnection?.id
                )
                ctx.insert(s)
                try? ctx.save()
                if activity.autoStartTimer, activity.timerMinutes > 0 {
                    FocusTimer.shared.start(
                        title: activity.title,
                        minutes: activity.timerMinutes,
                        hex: activity.accentHex ?? Theme.primaryHex,
                        session: s
                    )
                }
            }
            isLaunching = false
        }
    }
}

private struct AddTextResourceSheet: View {
    let type: ResourceType
    let tint: Color
    var onAdd: (String, String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var value = ""
    @State private var notes = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Add \(type.label)", systemImage: type.symbol).font(.title3.bold())
            TextField(type == .note ? "Note title" : "Name", text: $name)
            if type == .website || type == .shortcut {
                TextField(type == .website ? "URL, e.g. kaggle.com/learn" : "Target URL or shortcut link", text: $value)
            }
            if type == .note {
                TextEditor(text: $notes)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 110)
                    .background(Theme.bg.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add") {
                    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    var cleanURL: String?
                    if type == .website || type == .shortcut {
                        var s = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if type == .website && !s.isEmpty && !s.contains("://") { s = "https://" + s }
                        cleanURL = s.isEmpty ? nil : s
                    }
                    let finalName = cleanName.isEmpty ? (URL(string: cleanURL ?? "")?.host ?? type.label) : cleanName
                    let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    onAdd(finalName, cleanURL, cleanNotes.isEmpty ? nil : cleanNotes)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 440)
        .background(Theme.bg)
    }
}

private struct ResourceEditorSheet: View {
    @Bindable var resource: Resource
    let tint: Color
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var url = ""
    @State private var path = ""
    @State private var notes = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Edit \(resource.type.label)", systemImage: resource.type.symbol).font(.title3.bold())
            TextField("Name", text: $name)
            if resource.type == .website || resource.type == .shortcut {
                TextField("URL", text: $url)
            }
            if resource.type == .file || resource.type == .folder || resource.type == .terminalProfile {
                TextField("Path", text: $path)
            }
            if resource.type == .note {
                TextEditor(text: $notes)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 110)
                    .background(Theme.bg.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanName.isEmpty { resource.name = cleanName }
                    if resource.type == .website || resource.type == .shortcut {
                        var s = url.trimmingCharacters(in: .whitespacesAndNewlines)
                        if resource.type == .website && !s.isEmpty && !s.contains("://") { s = "https://" + s }
                        resource.url = s.isEmpty ? nil : s
                    }
                    if resource.type == .file || resource.type == .folder || resource.type == .terminalProfile {
                        let p = path.trimmingCharacters(in: .whitespacesAndNewlines)
                        resource.path = p.isEmpty ? nil : p
                    }
                    if resource.type == .note {
                        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        resource.notes = n.isEmpty ? nil : n
                    }
                    resource.workspace?.updatedAt = .now
                    try? ctx.save()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 440)
        .background(Theme.bg)
        .onAppear {
            name = resource.name
            url = resource.url ?? ""
            path = resource.path ?? ""
            notes = resource.notes ?? ""
        }
    }
}

private struct WorkspaceMetaEditorSheet: View {
    @Bindable var workspace: Workspace
    let tint: Color
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var summary = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit workspace").font(.title3.bold())
            TextField("Workspace name", text: $name)
            TextField("Summary (optional)", text: $summary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { workspace.name = trimmed }
                    let s = summary.trimmingCharacters(in: .whitespacesAndNewlines)
                    workspace.summary = s.isEmpty ? nil : s
                    workspace.updatedAt = .now
                    try? ctx.save()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 400)
        .background(Theme.bg)
        .onAppear {
            name = workspace.name
            summary = workspace.summary ?? ""
        }
    }
}
