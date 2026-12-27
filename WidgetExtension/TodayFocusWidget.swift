import SwiftUI
import WidgetKit
import FocusDeckShared

/// Medium Widget: "Today's Focus" — greeting & date, daily progress ring, floating activity orbs, and next suggestion.
struct TodayFocusWidget: Widget {
    let kind = "TodayFocusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WidgetDataProvider()) { entry in
            TodayFocusView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground(
                        accent: Color(hex: entry.snapshot.suggestedActivity?.accentHex ?? "#A78BFA")
                    )
                }
                .widgetURL(WidgetDeepLink.home.url)
        }
        .configurationDisplayName("Today's Focus")
        .description("Today's progress, floating activity orbs, and suggested focus.")
        .supportedFamilies([.systemMedium])
    }
}

struct TodayFocusView: View {
    let entry: FocusDeckWidgetEntry
    private var snapshot: WidgetSnapshot { entry.snapshot }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: entry.date)
        let base: String
        switch hour {
        case 5..<12: base = "Morning"
        case 12..<18: base = "Afternoon"
        case 18..<22: base = "Evening"
        default: base = "Night"
        }
        if let name = snapshot.displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            let first = name.split(separator: " ").first.map(String.init) ?? name
            return "\(base), \(first)"
        }
        return base
    }

    var body: some View {
        HStack(spacing: 16) {
            // Left: greeting, date & daily progress ring
            VStack(alignment: .leading, spacing: 8) {
                Link(destination: WidgetDeepLink.home.url) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(greeting)
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(.white)
                        Text(entry.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                            .font(.caption2)
                            .foregroundStyle(WidgetTheme.textDim)
                    }
                }

                Spacer(minLength: 0)

                Link(destination: WidgetDeepLink.planning(weekStart: snapshot.weekStart).url) {
                    HStack(spacing: 10) {
                        ZStack {
                            WidgetProgressRing(
                                value: snapshot.dailyProgress,
                                color: WidgetTheme.primary,
                                lineWidth: 5,
                                label: "Daily progress, \(snapshot.dailyCompletedTasks) of \(snapshot.dailyTotalTasks) tasks"
                            )
                            Text("\(Int(snapshot.dailyProgress * 100))%")
                                .font(.system(.caption, design: .rounded).weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                        }
                        .frame(width: 48, height: 48)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(snapshot.dailyCompletedTasks)/\(snapshot.dailyTotalTasks)")
                                .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                            Text("tasks done")
                                .font(.system(size: 9))
                                .foregroundStyle(WidgetTheme.textDim)
                        }
                    }
                }
            }
            .frame(maxWidth: 126, alignment: .leading)

            Rectangle()
                .fill(WidgetTheme.stroke)
                .frame(width: 1)
                .padding(.vertical, 6)

            // Right: floating activity orbs & highlighted suggestion
            VStack(alignment: .leading, spacing: 10) {
                if snapshot.todayActivities.isEmpty {
                    Spacer()
                    Link(destination: WidgetDeepLink.freeLaunch.url) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(WidgetTheme.primary)
                            Text("Nothing scheduled · Start freely")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.86))
                        }
                    }
                    Spacer()
                } else {
                    HStack(spacing: 10) {
                        ForEach(snapshot.todayActivities.prefix(4)) { activity in
                            Link(destination: WidgetDeepLink.activity(id: activity.id).url) {
                                WidgetActivityOrb(activity: activity, size: 40)
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    if let primary = snapshot.suggestedActivity {
                        Link(destination: WidgetDeepLink.activity(id: primary.id).url) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(hex: primary.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(primary.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(primary.completedTasks)/\(primary.totalTasks)")
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(WidgetTheme.textDim)
                            }
                        }
                    }

                    if let next = snapshot.nextSuggestedActivity {
                        Text("Next · \(next.title)")
                            .font(.caption2)
                            .foregroundStyle(WidgetTheme.textMuted)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(2)
    }
}
