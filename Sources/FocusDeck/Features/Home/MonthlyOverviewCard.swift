import SwiftData
import SwiftUI

struct MonthlyOverviewSnapshot: Equatable {
    struct DeadlineItem: Identifiable, Equatable {
        let id: UUID
        let title: String
        let targetDate: Date
        let status: ObjectiveStatus
        let progress: ObjectiveProgress
    }

    let monthKey: MonthKey
    let hasPlan: Bool
    let intention: String?
    let totalObjectives: Int
    let completedObjectives: Int
    let trackedCompletedTasks: Int
    let trackedTotalTasks: Int
    let upcomingDeadlines: [DeadlineItem]
    let scheduledDaysInMonth: Set<Int>
}

@MainActor enum MonthlyOverviewProvider {
    static func snapshot(
        for key: MonthKey = MonthKey.current(),
        plans: [MonthlyPlan],
        weeklyPlans: [WeeklyPlan],
        tasks: [WeeklyTask]
    ) -> MonthlyOverviewSnapshot {
        let plan = plans.first { $0.year == key.year && $0.month == key.month }
        let objectives = plan?.sortedObjectives ?? []
        let nowStart = PlanningDateValidator.startOfToday()

        var trackedDone = 0
        var trackedTotal = 0
        var deadlines: [MonthlyOverviewSnapshot.DeadlineItem] = []

        for obj in objectives {
            let p = MonthlyPlanningService.progress(for: obj, allTasks: tasks)
            trackedDone += p.completed
            trackedTotal += p.total
            if let td = obj.targetDate, td >= nowStart, obj.status != .cancelled {
                deadlines.append(.init(id: obj.id, title: obj.title, targetDate: td, status: obj.status, progress: p))
            }
        }
        deadlines.sort { $0.targetDate < $1.targetDate }

        let cal = Calendar.current
        let gridDates = key.calendarGridDates().filter { cal.component(.month, from: $0) == key.month }
        var activeDays: Set<Int> = []
        for date in gridDates {
            let weekStart = Week.start(of: date)
            let weekdayIdx = (Week.calendar.component(.weekday, from: date) + 5) % 7
            if let weekday = Weekday.from(index: weekdayIdx),
               let wp = weeklyPlans.first(where: { Week.isSameWeek($0.weekStart, weekStart) }),
               !wp.connections(on: weekday).isEmpty {
                activeDays.insert(cal.component(.day, from: date))
            }
        }

        return MonthlyOverviewSnapshot(
            monthKey: key,
            hasPlan: plan != nil,
            intention: plan?.intention,
            totalObjectives: objectives.count,
            completedObjectives: objectives.filter { $0.status == .completed }.count,
            trackedCompletedTasks: trackedDone,
            trackedTotalTasks: trackedTotal,
            upcomingDeadlines: Array(deadlines.prefix(3)),
            scheduledDaysInMonth: activeDays
        )
    }
}

/// Compact reusable monthly direction card shown on Home without duplicating the full calendar.
struct MonthlyOverviewCard: View {
    let snapshot: MonthlyOverviewSnapshot
    var onOpenMonth: () -> Void
    var onCreatePlan: () -> Void

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "moon.stars.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                Text(snapshot.monthKey.label)
                    .font(.caption.weight(.bold))
                Spacer()
                if snapshot.hasPlan {
                    Button {
                        withAnimation(Theme.spring) { expanded.toggle() }
                    } label: {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .buttonStyle(.borderless)
                }
                Button("Open Month") { onOpenMonth() }
                    .buttonStyle(.borderless)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            if !snapshot.hasPlan {
                HStack {
                    Text("No plan for this month yet.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                    Spacer()
                    Button("Create") { onCreatePlan() }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }
            } else {
                if let intention = snapshot.intention, !intention.isEmpty {
                    Text(intention)
                        .font(.callout.weight(.medium))
                        .lineLimit(2)
                }

                HStack(spacing: 12) {
                    Label("\(snapshot.completedObjectives)/\(snapshot.totalObjectives) objectives", systemImage: "target")
                        .font(.caption2)
                        .foregroundStyle(Theme.textDim)
                    Spacer()
                    if snapshot.trackedTotalTasks > 0 {
                        Text("\(snapshot.trackedCompletedTasks)/\(snapshot.trackedTotalTasks) linked")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Text("Not tracked")
                            .font(.caption2)
                            .foregroundStyle(Theme.textMuted)
                    }
                }

                if snapshot.totalObjectives == 0 {
                    Text("Add objectives in Month Planning to track direction.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                }

                if expanded && !snapshot.upcomingDeadlines.isEmpty {
                    Divider().overlay(Theme.stroke)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(snapshot.upcomingDeadlines) { item in
                            HStack(spacing: 6) {
                                Image(systemName: item.status.symbol)
                                    .font(.caption2)
                                    .foregroundStyle(Color.accentColor)
                                Text(item.title).font(.caption2).lineLimit(1)
                                Spacer()
                                Text(item.targetDate.formatted(.dateTime.month(.abbreviated).day()))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.bg.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.accentColor.opacity(0.22)))
        .contentShape(Rectangle())
        .onTapGesture {
            if snapshot.hasPlan { onOpenMonth() }
        }
    }
}
