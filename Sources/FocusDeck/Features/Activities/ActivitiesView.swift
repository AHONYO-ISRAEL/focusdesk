import SwiftUI
import SwiftData

/// Visual library of all user-created activities as translucent folder-like collections.
struct ActivitiesView: View {
    enum LayoutMode: String, CaseIterable, Identifiable {
        case grid, list
        var id: String { rawValue }
        var symbol: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
    }

    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.modelContext) private var ctx

    var onSelect: (Activity) -> Void

    @State private var layout: LayoutMode = .grid
    @State private var search = ""
    @State private var selectedCategory: String?
    @State private var creating = false
    @State private var editing: Activity?
    @State private var pendingDelete: Activity?
    @State private var toast: String?

    private var categories: [String] {
        Array(Set(activities.compactMap { $0.category?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Activity] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return activities
            .filter { activity in
                if let selectedCategory, activity.category != selectedCategory { return false }
                guard !q.isEmpty else { return true }
                return activity.title.lowercased().contains(q) ||
                    (activity.category?.lowercased().contains(q) ?? false) ||
                    (activity.weeklyObjective?.lowercased().contains(q) ?? false)
            }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                return lhs.title < rhs.title
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Compact toolbar
            HStack(spacing: 12) {
                Text("Activities")
                    .font(.system(size: 24, weight: .bold, design: .rounded))

                Spacer()

                TextField("Search…", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)

                HStack(spacing: 2) {
                    ForEach(LayoutMode.allCases) { mode in
                        Button {
                            withAnimation(Theme.spring) { layout = mode }
                        } label: {
                            Image(systemName: mode.symbol)
                                .frame(width: 28, height: 26)
                                .background(layout == mode ? Color.accentColor.opacity(0.24) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                .foregroundStyle(layout == mode ? .white : Theme.textDim)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mode == .grid ? "Grid view" : "List view")
                    }
                }
                .padding(3)
                .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))

                Button {
                    creating = true
                } label: {
                    Label("New activity", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            if !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryPill(label: "All", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(categories, id: \.self) { category in
                            categoryPill(label: category, isSelected: selectedCategory == category) {
                                selectedCategory = (selectedCategory == category ? nil : category)
                            }
                        }
                    }
                }
            }

            ScrollView {
                if filtered.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.largeTitle)
                            .foregroundStyle(Theme.textDim)
                        Text(activities.isEmpty ? "No activities yet" : "No matching activities")
                            .font(.headline)
                        Button("Create activity") { creating = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .card()
                } else if layout == .grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 16)], spacing: 18) {
                        ForEach(filtered) { activity in
                            ActivityFolderTile(
                                activity: activity,
                                progress: activity.currentWeekConnection?.progress,
                                onOpen: { onSelect(activity) },
                                onLaunch: { launch(activity) }
                            )
                            .contextMenu {
                                Button("Open workspace") { onSelect(activity) }
                                Button("Launch all") { launch(activity) }
                                Button(activity.isPinned ? "Unpin" : "Pin") {
                                    activity.isPinned.toggle()
                                    try? ctx.save()
                                }
                                Button("Edit…") { editing = activity }
                                Divider()
                                Button("Delete", role: .destructive) {
                                    pendingDelete = activity
                                }
                            }
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 20)
                } else {
                    VStack(spacing: 10) {
                        ForEach(filtered) { activity in
                            listRow(activity)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
        .padding(26)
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
        .sheet(isPresented: $creating) {
            ActivityEditor(activity: nil)
        }
        .sheet(item: $editing) { ActivityEditor(activity: $0) }
        .confirmationDialog(
            "Delete \(pendingDelete?.title ?? "this activity")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete activity", role: .destructive) {
                if let a = pendingDelete {
                    if let ws = a.workspace { ctx.delete(ws) }
                    ctx.delete(a)
                    try? ctx.save()
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("The activity and its workspace resources will be removed. Historical sessions and weekly plans are kept.")
        }
    }

    private func categoryPill(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor.opacity(0.24) : Theme.surface.opacity(0.8), in: Capsule())
                .overlay(Capsule().stroke(isSelected ? Color.accentColor.opacity(0.6) : Theme.stroke))
                .foregroundStyle(isSelected ? .white : Theme.textDim)
        }
        .buttonStyle(.plain)
    }

    private func listRow(_ activity: Activity) -> some View {
        let tint = Color(hex: activity.accentHex ?? Theme.primaryHex)
        let resourceCount = activity.workspace?.resources.count ?? 0

        return HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.2))
                Image(systemName: activity.icon ?? "folder.fill")
                    .foregroundStyle(tint)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(activity.title).font(.headline)
                    if activity.isPinned {
                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(tint)
                    }
                }
                Text([activity.category, "\(resourceCount) resources"].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            Spacer()

            if let conn = activity.currentWeekConnection {
                HStack(spacing: 6) {
                    ProgressRing(value: conn.progress, color: tint, lineWidth: 3)
                        .frame(width: 22, height: 22)
                    Text("\(conn.completedTaskCount)/\(conn.tasks.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textDim)
                }
            }

            Button("Launch") { launch(activity) }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(tint)
                .disabled(activity.workspace == nil || (activity.workspace?.resources.filter({ $0.type != .note }).isEmpty ?? true))

            Button("Open") { onSelect(activity) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(tint)
        }
        .card(tint: tint, padding: 12)
        .contentShape(Rectangle())
        .onTapGesture { onSelect(activity) }
    }

    private func launch(_ activity: Activity) {
        Task {
            let results = await ActivityRunner.launch(activity, source: .free, modelContext: ctx)
            let failed = results.filter { $0.error != nil }
            withAnimation(Theme.spring) {
                toast = failed.isEmpty
                    ? "Launched \(activity.title) (\(results.count))"
                    : "\(failed.count) failed: " + failed.map { "\($0.name) (\($0.error!))" }.joined(separator: ", ")
            }
            try? await Task.sleep(for: .seconds(4))
            withAnimation(Theme.spring) { toast = nil }
        }
    }
}
