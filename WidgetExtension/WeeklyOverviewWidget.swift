import SwiftUI
import WidgetKit
import FocusDeckShared

/// Large Widget: "Weekly Overview" — week strip, weekly ring, simplified constellation, and interactive shared tasks.
struct WeeklyOverviewWidget: Widget {
    let kind = "WeeklyOverviewWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WidgetDataProvider()) { entry in
            WeeklyOverviewView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground(accent: WidgetTheme.primary)
                }
                .widgetURL(WidgetDeepLink.planning(weekStart: entry.snapshot.weekStart).url)
        }
        .configurationDisplayName("Weekly Overview")
        .description("Constellation snapshot, weekly strip, and today's shared tasks.")
        .supportedFamilies([.systemLarge])
    }
}

struct WeeklyOverviewView: View {
    let entry: FocusDeckWidgetEntry
    private var snapshot: WidgetSnapshot { entry.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Link(destination: WidgetDeepLink.planning(weekStart: snapshot.weekStart).url) {
                    HStack(spacing: 6) {
                        Text("WEEK \(snapshot.weekNumber)")
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(WidgetTheme.primary)
                        Text(snapshot.dateRangeLabel)
                            .font(.caption2)
                            .foregroundStyle(WidgetTheme.textDim)
                    }
                }
                Spacer()
                if entry.isStale {
                    Text("Sync pending")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.orange.opacity(0.9))
                }
            }

            // 7-day strip
            WidgetWeeklyStrip(days: snapshot.days)

            // Simplified floating constellation
            miniConstellation
                .frame(height: 128)
                .frame(maxWidth: .infinity)

            Rectangle()
                .fill(WidgetTheme.stroke)
                .frame(height: 1)

            // Today's scheduled activities & compact interactive shared task list
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("TODAY")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(WidgetTheme.textMuted)
                    Spacer()
                    Text("\(snapshot.dailyCompletedTasks)/\(snapshot.dailyTotalTasks) done")
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(WidgetTheme.textDim)
                }

                if snapshot.todayActivities.isEmpty {
                    Link(destination: WidgetDeepLink.freeLaunch.url) {
                        Text("Nothing scheduled today · Open FocusDeck to start freely")
                            .font(.caption2)
                            .foregroundStyle(WidgetTheme.textDim)
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(snapshot.todayActivities.prefix(2)) { activity in
                        let accent = Color(hex: activity.accentHex)
                        VStack(alignment: .leading, spacing: 3) {
                            Link(destination: WidgetDeepLink.activity(id: activity.id).url) {
                                HStack(spacing: 6) {
                                    Image(systemName: activity.icon)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(accent)
                                    Text(activity.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(activity.completedTasks)/\(activity.totalTasks)")
                                        .font(.system(size: 9).monospacedDigit())
                                        .foregroundStyle(WidgetTheme.textDim)
                                }
                            }
                            ForEach(activity.tasks.prefix(2)) { task in
                                WidgetTaskIndicator(task: task, accent: accent)
                                    .padding(.leading, 14)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(2)
    }

    private var miniConstellation: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width * 0.34, geo.size.height * 0.38)
            let items = Array(snapshot.weekActivities.prefix(5))

            ZStack {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, activity in
                    let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(items.count, 1))
                    let pt = CGPoint(x: center.x + radius * 1.4 * cos(angle), y: center.y + radius * sin(angle))
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: pt)
                    }
                    .stroke(
                        Color(hex: activity.accentHex).opacity(0.28),
                        style: StrokeStyle(lineWidth: 1, dash: [3, 4])
                    )
                }

                // Center weekly progress ring
                Link(destination: WidgetDeepLink.planning(weekStart: snapshot.weekStart).url) {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [WidgetTheme.primary.opacity(0.28), WidgetTheme.surface],
                                    center: .center,
                                    startRadius: 4,
                                    endRadius: 34
                                )
                            )
                        WidgetProgressRing(
                            value: snapshot.weeklyProgress,
                            color: WidgetTheme.primary,
                            lineWidth: 5,
                            label: "Weekly progress, \(snapshot.weeklyCompletedTasks) of \(snapshot.weeklyTotalTasks) tasks"
                        )
                        Text("\(Int(snapshot.weeklyProgress * 100))%")
                            .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .frame(width: 58, height: 58)
                    .shadow(color: WidgetTheme.primary.opacity(0.35), radius: 14)
                }
                .position(center)

                // Floating activity orbs
                ForEach(Array(items.enumerated()), id: \.element.id) { index, activity in
                    let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(items.count, 1))
                    let pt = CGPoint(x: center.x + radius * 1.4 * cos(angle), y: center.y + radius * sin(angle))
                    Link(destination: WidgetDeepLink.activity(id: activity.id).url) {
                        WidgetActivityOrb(activity: activity, size: 32)
                    }
                    .position(pt)
                }
            }
        }
    }
}
