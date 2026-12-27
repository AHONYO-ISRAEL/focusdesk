import SwiftUI

/// Isolated, read-only preview of FocusDeck's Home dashboard using `PreviewDashboardProvider`.
/// No data is persisted, no widgets are updated, and no real resources or notifications are triggered.
struct PreviewDashboardView: View {
    var onExit: () -> Void
    var onStartSetup: () -> Void

    @State private var selectedDay: Weekday = Weekday.today
    @State private var snapshot: DashboardSnapshot = PreviewDashboardProvider().loadSnapshot(for: Week.start, selectedDay: Weekday.today)
    @State private var notice: String?

    var body: some View {
        ZStack {
            DotGridBackground()

            VStack(spacing: 12) {
                previewBanner

                // Compact header
                HStack(spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("FocusDeck Preview")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                        Text(Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                            .font(.callout)
                            .foregroundStyle(Theme.textDim)
                        Text("W\(snapshot.weekNumber)")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.20), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text("\(snapshot.weeklyCompletedTasks)/\(snapshot.weeklyTotalTasks) weekly tasks")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }

                // 7-day strip
                HStack(spacing: 6) {
                    ForEach(snapshot.days) { day in
                        Button {
                            withAnimation(Theme.spring) {
                                selectedDay = day.weekday
                                snapshot = PreviewDashboardProvider().loadSnapshot(for: Week.start, selectedDay: day.weekday)
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Text(day.weekday.tinyLabel)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(day.isToday ? Color.accentColor : Theme.textMuted)
                                Text("\(day.dayNumber)")
                                    .font(.system(size: 12, weight: day.isToday ? .bold : .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(day.isToday ? .white : Theme.textDim)
                                HStack(spacing: 3) {
                                    if day.accentHexes.isEmpty {
                                        Circle().fill(Color.white.opacity(0.08)).frame(width: 5, height: 5)
                                    } else {
                                        ForEach(Array(day.accentHexes.prefix(4).enumerated()), id: \.offset) { _, hex in
                                            Circle().fill(Color(hex: hex)).frame(width: 5.5, height: 5.5)
                                        }
                                    }
                                }
                                .frame(height: 8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(day.isToday ? Color.accentColor.opacity(0.20) : .clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(day.isToday ? Color.accentColor.opacity(0.5) : .clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke))

                HStack(spacing: 14) {
                    previewConstellation
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    previewDailyPanel
                        .frame(width: 310)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(22)
        }
        .overlay(alignment: .bottom) {
            if let notice {
                Text(notice)
                    .font(.callout)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var previewBanner: some View {
        HStack(spacing: 12) {
            Label("Preview mode — example data only (nothing is saved)", systemImage: "eye.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: "#FBBF24"))
            Spacer()
            Button("Exit preview", action: onExit)
                .buttonStyle(.bordered)
                .controlSize(.small)
            Button("Start my own setup", action: onStartSetup)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(hex: "#FBBF24").opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "#FBBF24").opacity(0.35)))
    }

    private var previewConstellation: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = max(110, min(geo.size.width / 1.25, geo.size.height * 0.95) * 0.35)
            let items = snapshot.weekActivities

            ZStack {
                Ellipse()
                    .stroke(Color.white.opacity(0.05), style: StrokeStyle(lineWidth: 1, dash: [2, 8]))
                    .frame(width: radius * 2.28, height: radius * 2.0)
                    .position(center)

                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(items.count, 1))
                    let pt = CGPoint(x: center.x + radius * 1.14 * cos(angle), y: center.y + radius * sin(angle))
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: pt)
                    }
                    .stroke(Color(hex: item.accentHex).opacity(0.28), style: StrokeStyle(lineWidth: 1.2, dash: [4, 6]))
                }

                // Central node
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color.accentColor.opacity(0.30), Theme.surface.opacity(0.95)], center: .center, startRadius: 6, endRadius: 82))
                    ProgressRing(value: snapshot.weeklyProgress, color: .accentColor, lineWidth: 9)
                    VStack(spacing: 2) {
                        Text("\(Int(snapshot.weeklyProgress * 100))%")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                        Text("WEEK \(snapshot.weekNumber)")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.6)
                            .foregroundStyle(Theme.textDim)
                    }
                }
                .frame(width: 146, height: 146)
                .shadow(color: Color.accentColor.opacity(0.32), radius: 24)
                .position(center)

                // Orbital preview nodes
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let angle = -Double.pi / 2 + (2 * Double.pi * Double(index)) / Double(max(items.count, 1))
                    let pt = CGPoint(x: center.x + radius * 1.14 * cos(angle), y: center.y + radius * sin(angle))
                    let tint = Color(hex: item.accentHex)

                    VStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(RadialGradient(colors: [tint.opacity(0.26), Theme.surface.opacity(0.9)], center: .center, startRadius: 4, endRadius: 46))
                            ProgressRing(value: item.progress, color: tint, lineWidth: 4)
                            Image(systemName: item.icon)
                                .font(.title2)
                                .foregroundStyle(tint)
                        }
                        .frame(width: 84, height: 84)
                        Text(item.title)
                            .font(.callout.weight(.medium))
                    }
                    .position(pt)
                    .onTapGesture { showReadOnlyNotice("Preview is read-only — launch works in your live space.") }
                }
            }
        }
    }

    private var previewDailyPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedDay.fullLabel).font(.headline)
                    Text("\(snapshot.dailyCompletedTasks)/\(snapshot.dailyTotalTasks) tasks")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                Spacer()
                ZStack {
                    ProgressRing(value: snapshot.dailyProgress, color: .accentColor, lineWidth: 4)
                    Text("\(Int(snapshot.dailyProgress * 100))%")
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                }
                .frame(width: 40, height: 40)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(snapshot.todayActivities) { item in
                        let tint = Color(hex: item.accentHex)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: item.icon).font(.caption).foregroundStyle(tint)
                                Text(item.title).font(.callout.weight(.semibold))
                                Spacer()
                                Text("\(item.completedCount)/\(item.tasks.count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(Theme.textDim)
                            }
                            ForEach(item.tasks) { task in
                                HStack(spacing: 8) {
                                    Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                        .foregroundStyle(task.completed ? tint : Theme.textDim)
                                    Text(task.title)
                                        .font(.caption)
                                        .strikethrough(task.completed)
                                        .foregroundStyle(task.completed ? Theme.textDim : .primary)
                                }
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(tint.opacity(0.22)))
                    }
                }
            }

            Spacer()

            Button(action: onStartSetup) {
                Label("Create my own space", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.stroke))
    }

    private func showReadOnlyNotice(_ text: String) {
        withAnimation(Theme.spring) { notice = text }
        Task {
            try? await Task.sleep(for: .seconds(2.8))
            withAnimation(Theme.spring) {
                if notice == text { notice = nil }
            }
        }
    }
}
