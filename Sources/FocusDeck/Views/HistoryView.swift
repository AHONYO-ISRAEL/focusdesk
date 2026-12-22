import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Query(sort: \WeekTemplate.name) private var templates: [WeekTemplate]

    private func templateName(for id: UUID?) -> String? {
        guard let id else { return nil }
        return templates.first { $0.id == id }?.name
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("History").font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Weekly plans preserve their connected activities and completed task states independently of templates.")
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                }

                if plans.isEmpty {
                    Text("No weekly plans recorded yet.")
                        .foregroundStyle(Theme.textDim)
                        .card()
                } else {
                    ForEach(plans) { plan in
                        planCard(plan)
                    }
                }
            }
            .padding(28)
        }
    }

    private func planCard(_ plan: WeeklyPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Week \(plan.weekNumber)").font(.title3.bold())
                        Text(plan.dateRangeLabel)
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                        if plan.isCurrentWeek {
                            Text("CURRENT")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.8)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.22), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                        if let tplName = templateName(for: plan.templateID) {
                            Text("From: \(tplName)")
                                .font(.caption2)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Theme.bg.opacity(0.7), in: Capsule())
                                .foregroundStyle(Theme.textDim)
                        }
                    }
                    Text("\(plan.connections.count) activities · \(plan.completedTaskCount)/\(plan.totalTaskCount) weekly tasks completed")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                ZStack {
                    ProgressRing(value: plan.progress, color: .accentColor, lineWidth: 5)
                    Text("\(Int(plan.progress * 100))%")
                        .font(.caption.bold())
                }
                .frame(width: 48, height: 48)
            }

            if !plan.connections.isEmpty {
                Divider().overlay(Theme.stroke)
                ForEach(plan.sortedConnections) { conn in
                    let tint = Color(hex: conn.activity?.accentHex ?? "#7C9CFF")
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: conn.activity?.icon ?? "circle.fill")
                                .foregroundStyle(tint)
                            Text(conn.activity?.title ?? "Removed activity")
                                .font(.callout.weight(.semibold))
                            Text(conn.selectedDays.map(\.shortLabel).joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(Theme.textDim)
                            Spacer()
                            Text("\(conn.completedTaskCount)/\(conn.tasks.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(tint)
                        }
                        if !conn.tasks.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(conn.sortedTasks) { task in
                                    HStack(spacing: 6) {
                                        Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                            .font(.caption2)
                                            .foregroundStyle(task.completed ? tint : Theme.textDim)
                                        Text(task.title)
                                            .font(.caption)
                                            .strikethrough(task.completed)
                                            .foregroundStyle(task.completed ? Theme.textDim : .primary)
                                    }
                                    .padding(.leading, 22)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: plan.isCurrentWeek ? .accentColor : .clear)
    }
}
