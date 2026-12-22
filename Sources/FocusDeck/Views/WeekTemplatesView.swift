import SwiftUI
import SwiftData

/// Saves the current weekly plan's connections as a reusable WeekTemplate.
struct SaveAsTemplateSheet: View {
    let plan: WeeklyPlan
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var kind: WeekTemplateKind = .routine

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Save week as template").font(.title2.bold())
            Text("Copies \(plan.connections.count) connected activities, their active days, default task titles, and notes. Future changes to the template won't alter this week.")
                .font(.caption)
                .foregroundStyle(Theme.textDim)

            VStack(alignment: .leading, spacing: 10) {
                TextField("Template name (e.g. Normal Week)", text: $name)
                TextField("Description (optional)", text: $description)
                Picker("Type", selection: $kind) {
                    ForEach(WeekTemplateKind.allCases) { k in
                        Text(k.label).tag(k)
                    }
                }
                .pickerStyle(.segmented)
            }
            .card()

            if !plan.connections.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(plan.sortedConnections) { conn in
                            HStack {
                                Image(systemName: conn.activity?.icon ?? "circle.fill")
                                    .foregroundStyle(Color(hex: conn.activity?.accentHex ?? "#7C9CFF"))
                                Text(conn.activity?.title ?? "Activity").font(.callout.weight(.medium))
                                Spacer()
                                Text(conn.selectedDays.map(\.shortLabel).joined(separator: " "))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textDim)
                                Text("· \(conn.tasks.count) tasks")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                    }
                }
                .frame(maxHeight: 160)
                .card()
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save template", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 480)
        .background(Theme.bg)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)

        let template = WeekTemplate(name: trimmedName, description: trimmedDesc.isEmpty ? nil : trimmedDesc, kind: kind)
        ctx.insert(template)

        for conn in plan.connections {
            guard let activityID = conn.activity?.id else { continue }
            let tc = TemplateActivity(
                activityID: activityID,
                selectedDays: conn.selectedDays,
                defaultTaskTitles: conn.sortedTasks.map(\.title),
                notes: conn.notes
            )
            tc.template = template
            ctx.insert(tc)
            template.connections.append(tc)
        }

        try? ctx.save()
        dismiss()
    }
}

/// Manages reusable weekly templates and applies them as independent weekly plans.
struct WeekTemplatesSheet: View {
    let targetPlan: WeeklyPlan
    @Query(sort: \WeekTemplate.updatedAt, order: .reverse) private var templates: [WeekTemplate]
    @Query(sort: \Activity.title) private var activities: [Activity]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var editingTemplate: WeekTemplate?
    @State private var creatingTemplate = false
    @State private var applyTarget: WeekTemplate?
    @State private var applyWeekOffset = 0
    @State private var replaceExisting = true

    private var activitiesByID: [UUID: Activity] {
        Dictionary(uniqueKeysWithValues: activities.map { ($0.id, $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week templates").font(.title2.bold())
                    Text("Reusable routines applied as independent weekly plans.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                Button {
                    creatingTemplate = true
                } label: {
                    Label("New template", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            if templates.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.on.square.dashed")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.textDim)
                    Text("No templates yet")
                        .font(.headline)
                    Text("Save your current week as a template or create a new routine.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .card()
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(templates) { template in
                            templateCard(template)
                        }
                    }
                }
                .frame(maxHeight: 420)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
            }
        }
        .padding(24)
        .frame(width: 620, height: 580)
        .background(Theme.bg)
        .sheet(item: $editingTemplate) { t in
            TemplateEditorSheet(template: t, activities: activities)
        }
        .sheet(isPresented: $creatingTemplate) {
            TemplateEditorSheet(template: nil, activities: activities)
        }
        .sheet(item: $applyTarget) { template in
            VStack(alignment: .leading, spacing: 16) {
                Text("Apply \"\(template.name)\"").font(.title3.bold())
                Picker("Target week", selection: $applyWeekOffset) {
                    Text("Current viewed week (W\(targetPlan.weekNumber))").tag(0)
                    Text("Next week (W\(Week.weekNumber(for: Week.shift(targetPlan.weekStart, byWeeks: 1))))").tag(1)
                    Text("In 2 weeks (W\(Week.weekNumber(for: Week.shift(targetPlan.weekStart, byWeeks: 2))))").tag(2)
                }
                Toggle("Replace existing connections in target week", isOn: $replaceExisting)
                Text("Creates an independent copy of activities, active days, and default tasks. Editing the template later won't affect the generated week.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                HStack {
                    Spacer()
                    Button("Cancel") { applyTarget = nil }
                    Button("Apply template") {
                        let destStart = Week.shift(targetPlan.weekStart, byWeeks: applyWeekOffset)
                        let destPlan = Week.ensurePlan(for: destStart, in: ctx)
                        Week.apply(template: template, to: destPlan, replaceExisting: replaceExisting, in: ctx)
                        applyTarget = nil
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
            .frame(width: 460)
            .background(Theme.bg)
        }
    }

    private func templateCard(_ template: WeekTemplate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(template.name).font(.headline)
                        Text(template.kind.label)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.18), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                    if let desc = template.templateDescription, !desc.isEmpty {
                        Text(desc).font(.caption).foregroundStyle(Theme.textDim)
                    }
                }
                Spacer()
                Button("Apply…") {
                    applyWeekOffset = 0
                    replaceExisting = true
                    applyTarget = template
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Menu {
                    Button("Edit…") { editingTemplate = template }
                    Button("Duplicate") { duplicate(template) }
                    Divider()
                    Button("Delete", role: .destructive) {
                        ctx.delete(template)
                        try? ctx.save()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
            }

            if !template.connections.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(template.connections) { tc in
                        let activity = activitiesByID[tc.activityID]
                        HStack(spacing: 8) {
                            Image(systemName: activity?.icon ?? "circle.fill")
                                .foregroundStyle(Color(hex: activity?.accentHex ?? "#7C9CFF"))
                                .frame(width: 16)
                            Text(activity?.title ?? "Deleted activity")
                                .font(.callout)
                            Spacer()
                            HStack(spacing: 3) {
                                ForEach(Weekday.allCases) { day in
                                    let on = tc.selectedDays.contains(day)
                                    Text(day.tinyLabel)
                                        .font(.system(size: 9, weight: .bold))
                                        .frame(width: 16, height: 16)
                                        .background(on ? Color(hex: activity?.accentHex ?? "#7C9CFF").opacity(0.28) : .clear, in: Circle())
                                        .foregroundStyle(on ? Color.white : Theme.textDim.opacity(0.5))
                                }
                            }
                            Text("\(tc.defaultTaskTitles.count) tasks")
                                .font(.caption2)
                                .foregroundStyle(Theme.textDim)
                                .frame(width: 52, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func duplicate(_ template: WeekTemplate) {
        let copy = WeekTemplate(name: "\(template.name) Copy", description: template.templateDescription, kind: template.kind)
        ctx.insert(copy)
        for tc in template.connections {
            let newTC = TemplateActivity(
                activityID: tc.activityID,
                selectedDays: tc.selectedDays,
                defaultTaskTitles: tc.defaultTaskTitles,
                notes: tc.notes
            )
            newTC.template = copy
            ctx.insert(newTC)
            copy.connections.append(newTC)
        }
        try? ctx.save()
    }
}

private struct DraftTemplateConnection: Identifiable {
    let id = UUID()
    var activityID: UUID
    var selectedDays: Set<Weekday>
    var defaultTaskTitles: [String]
    var notes: String
    var newTask = ""
}

struct TemplateEditorSheet: View {
    var template: WeekTemplate?
    let activities: [Activity]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var name = ""
    @State private var description = ""
    @State private var kind: WeekTemplateKind = .routine
    @State private var connections: [DraftTemplateConnection] = []
    @State private var selectedActivityID: UUID?

    private var activitiesByID: [UUID: Activity] {
        Dictionary(uniqueKeysWithValues: activities.map { ($0.id, $0) })
    }

    private var availableActivities: [Activity] {
        let used = Set(connections.map(\.activityID))
        return activities.filter { !used.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(template == nil ? "New template" : "Edit template").font(.title2.bold())
                    Text("Editing this template will not modify weeks already created from it.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)

                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Template name", text: $name)
                        TextField("Description (optional)", text: $description)
                        Picker("Type", selection: $kind) {
                            ForEach(WeekTemplateKind.allCases) { k in Text(k.label).tag(k) }
                        }
                        .pickerStyle(.segmented)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Template activities").font(.headline)
                            Spacer()
                            if !availableActivities.isEmpty {
                                Picker("Activity", selection: $selectedActivityID) {
                                    ForEach(availableActivities) { a in Text(a.title).tag(Optional(a.id)) }
                                }
                                .labelsHidden()
                                .frame(width: 170)
                                Button("Add") {
                                    if let id = selectedActivityID ?? availableActivities.first?.id {
                                        connections.append(DraftTemplateConnection(activityID: id, selectedDays: [.monday, .wednesday, .friday], defaultTaskTitles: [], notes: ""))
                                        selectedActivityID = availableActivities.first(where: { $0.id != id })?.id
                                    }
                                }
                            }
                        }

                        ForEach($connections) { $conn in
                            let activity = activitiesByID[conn.activityID]
                            let tint = Color(hex: activity?.accentHex ?? "#7C9CFF")
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: activity?.icon ?? "circle.fill").foregroundStyle(tint)
                                    Text(activity?.title ?? "Activity").font(.headline)
                                    Spacer()
                                    Button {
                                        connections.removeAll { $0.id == conn.id }
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }
                                    .buttonStyle(.borderless)
                                }

                                HStack(spacing: 6) {
                                    ForEach(Weekday.allCases) { day in
                                        let on = conn.selectedDays.contains(day)
                                        Button {
                                            if on { conn.selectedDays.remove(day) }
                                            else { conn.selectedDays.insert(day) }
                                        } label: {
                                            Text(day.shortLabel)
                                                .font(.caption.weight(.semibold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 5)
                                                .background(on ? tint.opacity(0.25) : Theme.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
                                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? tint : Theme.stroke))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                ForEach(Array(conn.defaultTaskTitles.enumerated()), id: \.offset) { idx, _ in
                                    HStack {
                                        TextField("Default task", text: $conn.defaultTaskTitles[idx])
                                        Button {
                                            conn.defaultTaskTitles.remove(at: idx)
                                        } label: {
                                            Image(systemName: "trash").foregroundStyle(Theme.textDim)
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                }
                                HStack {
                                    TextField("Add default task…", text: $conn.newTask)
                                        .onSubmit { addDefaultTask(&conn) }
                                    Button("Add") { addDefaultTask(&conn) }
                                        .disabled(conn.newTask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                                TextField("Optional notes", text: $conn.notes)
                            }
                            .padding(12)
                            .background(Theme.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke))
                        }
                    }
                    .card()
                }
                .padding(24)
            }

            Divider().overlay(Theme.stroke)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save template", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .textFieldStyle(.roundedBorder)
        .frame(width: 580, height: 640)
        .background(Theme.bg)
        .onAppear(perform: load)
    }

    private func addDefaultTask(_ conn: inout DraftTemplateConnection) {
        let trimmed = conn.newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        conn.defaultTaskTitles.append(trimmed)
        conn.newTask = ""
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let template {
            name = template.name
            description = template.templateDescription ?? ""
            kind = template.kind
            connections = template.connections.map {
                DraftTemplateConnection(
                    activityID: $0.activityID,
                    selectedDays: Set($0.selectedDays),
                    defaultTaskTitles: $0.defaultTaskTitles,
                    notes: $0.notes ?? ""
                )
            }
        }
        selectedActivityID = availableActivities.first?.id
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)

        let target = template ?? {
            let t = WeekTemplate(name: trimmedName, description: nil, kind: kind)
            ctx.insert(t)
            return t
        }()
        target.name = trimmedName
        target.templateDescription = trimmedDesc.isEmpty ? nil : trimmedDesc
        target.kind = kind
        target.updatedAt = .now

        for old in Array(target.connections) {
            ctx.delete(old)
        }
        target.connections = []

        for d in connections {
            let titles = d.defaultTaskTitles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let trimmedNotes = d.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let tc = TemplateActivity(
                activityID: d.activityID,
                selectedDays: Array(d.selectedDays).sorted(),
                defaultTaskTitles: titles,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes
            )
            tc.template = target
            ctx.insert(tc)
            target.connections.append(tc)
        }

        try? ctx.save()
        dismiss()
    }
}
