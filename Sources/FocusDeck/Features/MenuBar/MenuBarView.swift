import AppKit
import SwiftUI
import SwiftData

struct MenuBarView: View {
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @Environment(\.modelContext) private var ctx
    @State private var statusMessage: String?

    private var currentPlan: WeeklyPlan? {
        plans.first { $0.isCurrentWeek }
    }

    private var todayConnections: [WeeklyActivity] {
        currentPlan?.connections(on: Weekday.today) ?? []
    }

    private var dailyProgress: Double {
        let total = todayConnections.reduce(0) { $0 + $1.tasks.count }
        guard total > 0 else { return 0 }
        let done = todayConnections.reduce(0) { $0 + $1.completedTaskCount }
        return Double(done) / Double(total)
    }

    var body: some View {
        let timer = FocusTimer.shared
        VStack(alignment: .leading, spacing: 12) {
            // Daily completion header
            HStack(spacing: 10) {
                ProgressRing(value: dailyProgress, color: .accentColor, lineWidth: 3.5)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Weekday.today.fullLabel)
                        .font(.callout.weight(.semibold))
                    Text("\(Int(dailyProgress * 100))% complete · W\(Week.weekNumber(for: Week.start))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if let title = timer.title {
                HStack(spacing: 8) {
                    Image(systemName: "timer").foregroundStyle(Color(hex: timer.hex))
                    Text(title).font(.caption.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(timer.label).font(.caption.monospacedDigit().bold())
                    Button { timer.toggle() } label: { Image(systemName: timer.running ? "pause.fill" : "play.fill") }
                        .buttonStyle(.borderless)
                }
                .padding(8)
                .background(Color(hex: timer.hex).opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            }

            Divider()

            Text("Today's activities").font(.caption2.bold()).foregroundStyle(.secondary)

            if todayConnections.isEmpty {
                Text("Nothing scheduled today").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(todayConnections) { conn in
                    if let a = conn.activity {
                        let tint = Color(hex: a.accentHex ?? Theme.primaryHex)
                        HStack(spacing: 8) {
                            Image(systemName: a.icon ?? "folder.fill").foregroundStyle(tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.title).font(.callout.weight(.medium)).lineLimit(1)
                                ProgressView(value: conn.progress).tint(tint).frame(width: 120)
                            }
                            Spacer()
                            Button {
                                Task {
                                    let results = await ActivityRunner.launch(a, source: .scheduled, weeklyActivityID: conn.id, modelContext: ctx)
                                    let failed = results.compactMap { r in r.error.map { "\(r.name): \($0)" } }
                                    statusMessage = failed.isEmpty ? nil : failed.joined(separator: "\n")
                                }
                            } label: { Image(systemName: "play.fill") }
                                .buttonStyle(.borderless)
                                .disabled(a.workspace == nil)
                                .accessibilityLabel("Launch \(a.title)")
                        }
                    }
                }
            }

            if let statusMessage {
                Text(statusMessage).font(.caption2).foregroundStyle(.orange)
            }

            Divider()

            HStack {
                Button("Open FocusDeck") {
                    NSApplication.shared.setActivationPolicy(.regular)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                        window.makeKeyAndOrderFront(nil)
                    }
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))

                Spacer()

                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 280)
    }
}
