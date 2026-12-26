import SwiftUI
import WidgetKit
import FocusDeckShared

enum WidgetTheme {
    static let bg = Color(hex: "#090A0F")
    static let surface = Color(hex: "#14151F")
    static let primary = Color(hex: "#A78BFA")
    static let cyan = Color(hex: "#22D3EE")
    static let stroke = Color.white.opacity(0.09)
    static let textDim = Color.white.opacity(0.62)
    static let textMuted = Color.white.opacity(0.42)
}

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(
            red: Double((v >> 16) & 255) / 255,
            green: Double((v >> 8) & 255) / 255,
            blue: Double(v & 255) / 255
        )
    }
}

/// Atmospheric deep charcoal background with radial glow and subtle dotted texture for WidgetKit.
struct WidgetBackground: View {
    var accent: Color = WidgetTheme.primary

    var body: some View {
        ZStack {
            WidgetTheme.bg

            RadialGradient(
                colors: [accent.opacity(0.22), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 210
            )

            RadialGradient(
                colors: [WidgetTheme.cyan.opacity(0.10), .clear],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 180
            )

            Canvas { context, size in
                let spacing: CGFloat = 18
                let dotColor = Color.white.opacity(0.06)
                var y: CGFloat = spacing / 2
                while y < size.height {
                    var x: CGFloat = spacing / 2
                    while x < size.width {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)),
                            with: .color(dotColor)
                        )
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
    }
}

/// Circular progress ring with accessible VoiceOver value (never relies on color alone).
struct WidgetProgressRing: View {
    var value: Double
    var color: Color
    var lineWidth: CGFloat = 5
    var label: String = "Progress"

    var body: some View {
        let clamped = min(max(value, 0), 1)
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.11), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(clamped * 100)) percent")
    }
}

/// Floating translucent orb representing a single activity in the widget.
struct WidgetActivityOrb: View {
    let activity: WidgetActivitySnapshot
    var size: CGFloat = 42
    var showProgressRing: Bool = true
    var showLabel: Bool = false

    private var tint: Color { Color(hex: activity.accentHex) }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [tint.opacity(0.32), WidgetTheme.surface.opacity(0.92)],
                            center: .center,
                            startRadius: 2,
                            endRadius: size * 0.6
                        )
                    )
                    .overlay(Circle().stroke(tint.opacity(0.38), lineWidth: 0.9))

                if showProgressRing {
                    WidgetProgressRing(
                        value: activity.progress,
                        color: tint,
                        lineWidth: max(2.2, size * 0.068),
                        label: activity.title
                    )
                    .padding(1)
                }

                Image(systemName: activity.icon)
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(0.35), radius: 8)

            if showLabel {
                Text(activity.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(activity.title), \(Int(activity.progress * 100)) percent, \(activity.completedTasks) of \(activity.totalTasks) tasks")
    }
}

/// Compact 7-day horizontal strip for the large Weekly Overview widget.
struct WidgetWeeklyStrip: View {
    let days: [WidgetDaySnapshot]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(days) { day in
                VStack(spacing: 3) {
                    Text(day.tinyLabel)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(day.isToday ? WidgetTheme.primary : WidgetTheme.textMuted)

                    Text("\(day.dayNumber)")
                        .font(.system(size: 11, weight: day.isToday ? .bold : .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(day.isToday ? .white : WidgetTheme.textDim)

                    HStack(spacing: 2) {
                        if day.accentHexes.isEmpty {
                            Circle()
                                .fill(Color.white.opacity(0.10))
                                .frame(width: 4, height: 4)
                        } else {
                            ForEach(Array(day.accentHexes.prefix(3).enumerated()), id: \.offset) { _, hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 4.5, height: 4.5)
                            }
                            if day.allCompleted {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 6, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.88))
                            }
                        }
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(day.isToday ? WidgetTheme.primary.opacity(0.22) : Color.white.opacity(0.03))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(day.isToday ? WidgetTheme.primary.opacity(0.55) : Color.clear, lineWidth: 1)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Day \(day.dayNumber), \(day.accentHexes.count) activities\(day.isToday ? ", today" : "")\(day.allCompleted ? ", complete" : "")")
            }
        }
    }
}

/// Compact task row indicator (supports AppIntent interactive toggle on macOS 14+).
struct WidgetTaskIndicator: View {
    let task: WidgetTaskSnapshot
    let accent: Color

    var body: some View {
        Button(intent: ToggleWeeklyTaskIntent(taskID: task.id.uuidString)) {
            HStack(spacing: 6) {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(task.completed ? accent : WidgetTheme.textDim)
                Text(task.title)
                    .font(.caption2)
                    .strikethrough(task.completed)
                    .foregroundStyle(task.completed ? WidgetTheme.textMuted : .white.opacity(0.92))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(task.title), \(task.completed ? "completed" : "incomplete")")
        .accessibilityHint("Toggles completion status")
    }
}
