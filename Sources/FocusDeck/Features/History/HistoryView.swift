import SwiftUI
import SwiftData

struct HistoryView: View {
    enum HistoryTab: String, CaseIterable, Identifiable {
        case plans = "Weekly Plans"
        case reviews = "Monthly Reviews"
        case sessions = "Sessions"
        var id: String { rawValue }
    }

    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Query(sort: \WeekTemplate.name) private var templates: [WeekTemplate]
    @Query(sort: \ActivitySession.startedAt, order: .reverse) private var sessions: [ActivitySession]
    @Query(sort: \MonthlyReview.year, order: .reverse) private var reviews: [MonthlyReview]

    @State private var tab: HistoryTab = .plans
    @State private var selectedReview: MonthlyReview?

    private func templateName(for id: UUID?) -> String? {
        guard let id else { return nil }
        return templates.first { $0.id == id }?.name
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("History").font(.system(size: 28, weight: .bold, design: .rounded))
                        Text("Completed weekly plans and activity sessions are preserved even when templates or activities change.")
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                    }
                    Spacer()
                    Picker("View", selection: $tab) {
                        ForEach(HistoryTab.allCases) { t in Text(t.rawValue).tag(t) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 340)
                }

                switch tab {
                case .plans:
                    if plans.isEmpty {
                        Text("No weekly plans recorded yet.")
                            .foregroundStyle(Theme.textDim)
                            .card()
                    } else {
                        ForEach(plans) { plan in
                            planCard(plan)
                        }
                    }
                case .reviews:
                    if reviews.isEmpty {
                        Text("No monthly reviews saved yet. Once a month ends, open its review from Planning → Month to save a recap.")
                            .foregroundStyle(Theme.textDim)
                            .card()
                    } else {
                        ForEach(reviews) { review in
                            reviewRow(review)
                        }
                    }
                case .sessions:
                    if sessions.isEmpty {
                        Text("No activity sessions recorded yet. Launch an activity or start a focus timer to begin.")
                            .foregroundStyle(Theme.textDim)
                            .card()
                    } else {
                        ForEach(sessions) { session in
                            sessionRow(session)
                        }
                    }
                }
            }
            .padding(28)
        }
        .sheet(item: $selectedReview) { rev in
            MonthlyReviewSheet(monthKey: MonthKey(year: rev.year, month: rev.month), existingReview: rev)
        }
    }

    private func reviewRow(_ review: MonthlyReview) -> some View {
        let key = MonthKey(year: review.year, month: review.month)
        let snap = MonthlyPlanningService.decodeSnapshot(review.snapshotData)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(key.label).font(.title3.bold())
                    Text("Saved v\(review.version) · \(review.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                Button("Open review") { selectedReview = review }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let snap {
                HStack(spacing: 14) {
                    Label("\(snap.completedObjectives)/\(snap.totalObjectives) objectives", systemImage: "target")
                    Label("\(snap.weeklyTasksCompleted) tasks", systemImage: "checkmark.circle")
                    Label("\(snap.sessionsRecorded) sessions", systemImage: "timer")
                }
                .font(.caption)
                .foregroundStyle(Theme.textDim)
            }
            if let acc = review.accomplishments, !acc.isEmpty {
                Text(acc).font(.callout).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: Color(hex: "#5EEAD4"))
    }

    private func sessionRow(_ session: ActivitySession) -> some View {
        let tint = Color(hex: session.activity?.accentHex ?? Theme.primaryHex)
        let mins = max(0, Int(round(session.durationSeconds / 60)))
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(tint.opacity(0.18))
                Image(systemName: session.activity?.icon ?? "timer")
                    .foregroundStyle(tint)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(session.activity?.title ?? "Removed activity")
                        .font(.callout.weight(.semibold))
                    Text(session.source == .free ? "Free session" : "Scheduled")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tint.opacity(0.16), in: Capsule())
                        .foregroundStyle(tint)
                }
                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            Spacer()

            Text(session.endedAt == nil ? "Active" : "\(mins) min")
                .font(.callout.monospacedDigit().weight(.medium))
                .foregroundStyle(session.endedAt == nil ? .green : Theme.textDim)
        }
        .card(tint: tint, padding: 12)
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
