import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct DraftRes: Identifiable { let id = UUID(); var type: ResourceType; var name: String; var path: String?; var url: String?; var bundleID: String?; var bookmark: Data? }
struct DraftTask: Identifiable { let id = UUID(); var existing: TaskItem?; var title: String; var day: Int? }

struct ActivityEditor: View {
    var activity: Activity?
    var onCreated: ((Activity) -> Void)? = nil
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var title = ""; @State private var category = ""; @State private var objective = ""
    @State private var icon = "star.fill"; @State private var hex = Theme.accents[0]
    @State private var minutes = 25; @State private var autoStart = false
    @State private var res: [DraftRes] = []
    @State private var newURL = ""
    private let icons = ["star.fill", "hammer.fill", "chart.xyaxis.line", "cube.fill", "book.fill", "paintbrush.fill", "music.note", "dumbbell.fill", "brain.head.profile", "camera.fill", "leaf.fill", "bolt.fill"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(activity == nil ? "New activity" : "Edit activity").font(.title2.bold())
                group("Basics") {
                    TextField("Title", text: $title); TextField("Category", text: $category)
                    TextField("Weekly objective", text: $objective)
                    HStack { ForEach(icons, id: \.self) { i in
                        Image(systemName: i).frame(width: 28, height: 28)
                            .background(icon == i ? Color(hex: hex).opacity(0.3) : .clear, in: Circle())
                            .onTapGesture { icon = i } } }
                    HStack { ForEach(Theme.accents, id: \.self) { h in
                        Circle().fill(Color(hex: h)).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white, lineWidth: hex == h ? 2 : 0)).onTapGesture { hex = h } } }
                }
                group("Timer") {
                    Stepper("Focus session: \(minutes) min (0 = none)", value: $minutes, in: 0...180, step: 5)
                    Toggle("Start timer automatically when launching", isOn: $autoStart)
                }
                group("Workspace") {
                    ForEach(res) { r in
                        HStack { Image(systemName: r.type.symbol); Text(r.name); Spacer()
                            Button { res.removeAll { $0.id == r.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless) }
                    }
                    HStack {
                        Button("Add app…") { pickApp() }
                        Button("Add folder…") { pickPath(folder: true) }
                        Button("Add file…") { pickPath(folder: false) }
                    }
                    HStack {
                        TextField("Website, e.g. kaggle.com/learn", text: $newURL).onSubmit(addURL)
                        Button("Add", action: addURL).disabled(newURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                group("Weekly tasks") {
                    Text("Tasks and active weekdays are configured per week on each activity-week connection in the Plan canvas (so activities can be reused across weeks).")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                HStack {
                    if let a = activity { Button("Delete", role: .destructive) { ctx.delete(a); try? ctx.save(); dismiss() } }
                    Spacer()
                    Button("Cancel") { dismiss() }
                    Button("Save", action: save).buttonStyle(.borderedProminent).disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.padding(24)
        }
        .textFieldStyle(.roundedBorder)
        .frame(width: 580, height: 620)
        .onAppear(perform: load)
    }

    private func group<C: View>(_ name: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { Text(name).font(.headline); c() }
            .frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func load() {
        guard !loaded, let a = activity else { loaded = true; return }
        loaded = true
        title = a.title; category = a.category ?? ""; objective = a.weeklyObjective ?? ""
        icon = a.icon ?? icon; hex = a.accentHex ?? hex; minutes = a.timerMinutes; autoStart = a.autoStartTimer
        res = (a.workspace?.resources ?? []).sorted { $0.sortOrder < $1.sortOrder }.map {
            DraftRes(type: $0.type, name: $0.name, path: $0.path, url: $0.url, bundleID: $0.applicationIdentifier, bookmark: $0.securityScopedBookmark) }
    }

    private func addURL() {
        var s = newURL.trimmingCharacters(in: .whitespaces)
        if !s.contains("://") { s = "https://" + s }
        guard let u = URL(string: s), let host = u.host, !host.isEmpty else { return }
        res.append(DraftRes(type: .website, name: host, url: s)); newURL = ""
    }

    private func pickApp() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.application]; p.directoryURL = URL(fileURLWithPath: "/Applications")
        guard p.runModal() == .OK, let u = p.url else { return }
        res.append(DraftRes(type: .application, name: u.deletingPathExtension().lastPathComponent, bundleID: Bundle(url: u)?.bundleIdentifier))
    }
    private func pickPath(folder: Bool) {
        let p = NSOpenPanel(); p.canChooseDirectories = folder; p.canChooseFiles = !folder
        guard p.runModal() == .OK, let u = p.url else { return }
        res.append(DraftRes(type: folder ? .folder : .file, name: u.lastPathComponent, path: u.path,
                            bookmark: try? u.bookmarkData(options: .withSecurityScope)))
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        let trimmedCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedObjective = objective.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNew = (activity == nil)
        let a = activity ?? { let n = Activity(title: trimmedTitle, category: nil, icon: icon, accentHex: hex, objective: nil, weekStart: Week.start); ctx.insert(n); return n }()
        a.title = trimmedTitle; a.category = trimmedCategory.isEmpty ? nil : trimmedCategory; a.weeklyObjective = trimmedObjective.isEmpty ? nil : trimmedObjective
        a.icon = icon; a.accentHex = hex; a.timerMinutes = minutes; a.autoStartTimer = autoStart; a.updatedAt = .now

        if res.isEmpty {
            // Every activity owns a persistent workspace so resources can be added later.
            if a.workspace == nil {
                let w = Workspace(name: trimmedTitle)
                ctx.insert(w)
                a.workspace = w
            } else {
                a.workspace?.name = trimmedTitle
                a.workspace?.updatedAt = .now
            }
        } else {
            let ws = a.workspace ?? { let w = Workspace(name: trimmedTitle); ctx.insert(w); a.workspace = w; return w }()
            ws.name = trimmedTitle; ws.updatedAt = .now
            for r in Array(ws.resources) { ctx.delete(r) }
            ws.resources = []
            for (i, d) in res.enumerated() {
                let r = Resource(type: d.type, name: d.name, path: d.path, url: d.url, bundleID: d.bundleID, sortOrder: i)
                r.securityScopedBookmark = d.bookmark; ws.resources.append(r)
            }
        }
        try? ctx.save()
        if isNew { onCreated?(a) }
        dismiss()
    }
}
