import SwiftUI
import WidgetKit
import FocusDeckShared

/// Small Widget: "Daily Pulse" — weekday/date, prominent daily ring, and one suggested activity orb.
struct DailyPulseWidget: Widget {
    let kind = "DailyPulseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WidgetDataProvider()) { entry in
            DailyPulseView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground(
                        accent: Color(hex: entry.snapshot.suggestedActivity?.accentHex ?? "#A78BFA")
                    )
                }
                .widgetURL(WidgetDeepLink.home.url)
        }
        .configurationDisplayName("Daily Pulse")
        .description("Daily progress and your top suggested activity at a glance.")
        .supportedFamilies([.systemSmall])
    }
}

struct DailyPulseView: View {
    let entry: FocusDeckWidgetEntry
    private var snapshot: WidgetSnapshot { entry.snapshot }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day()))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetTheme.textDim)
                Spacer()
                Text("W\(snapshot.weekNumber)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(WidgetTheme.primary)
            }

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                ZStack {
                    WidgetProgressRing(
                        value: snapshot.dailyProgress,
                        color: WidgetTheme.primary,
                        lineWidth: 6,
                        label: "Daily progress, \(snapshot.dailyCompletedTasks) of \(snapshot.dailyTotalTasks) tasks"
                    )
                    Text("\(Int(snapshot.dailyProgress * 100))%")
                        .font(.system(.callout, design: .rounded).weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .frame(width: 60, height: 60)

                if let suggested = snapshot.suggestedActivity {
                    Link(destination: WidgetDeepLink.activity(id: suggested.id).url) {
                        WidgetActivityOrb(activity: suggested, size: 42)
                    }
                } else {
                    Link(destination: WidgetDeepLink.freeLaunch.url) {
                        ZStack {
                            Circle()
                                .strokeBorder(WidgetTheme.textDim.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(WidgetTheme.textDim)
                        }
                        .frame(width: 42, height: 42)
                        .accessibilityLabel("Open FocusDeck to start an activity")
                    }
                }
            }

            Spacer(minLength: 0)

            if let suggested = snapshot.suggestedActivity {
                Text("\(suggested.title) · \(suggested.completedTasks)/\(suggested.totalTasks)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
            } else {
                Text("Start freely")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(WidgetTheme.textDim)
            }
        }
        .padding(2)
    }
}
