import SwiftUI
import SwiftData

struct MenuBarView: View {
    @Query(sort: \WeeklyPlan.weekStart, order: .reverse) private var plans: [WeeklyPlan]
    @State private var statusMessage: String?
    private var connections: [WeeklyActivity] {
        plans.first(where: { $0.isCurrentWeek })?.sortedConnections ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Week \(Week.weekNumber(for: Week.start))").font(.caption).foregroundStyle(.secondary)
            ForEach(connections) { conn in
                if let a = conn.activity {
                    HStack {
                        Image(systemName: a.icon ?? "circle.fill").foregroundStyle(Color(hex: a.accentHex ?? "#7C9CFF"))
                        VStack(alignment: .leading) {
                            Text(a.title).font(.callout.weight(.medium))
                            ProgressView(value: conn.progress).frame(width: 110)
                        }
                        Spacer()
                        Button {
                            if let ws = a.workspace {
                                Task {
                                    let results = await WorkspaceLauncher().launch(ws, onNewDesktop: DesktopManager.launchInNewDesktop)
                                    let failed = results.compactMap { r in r.error.map { "\(r.name): \($0)" } }
                                    statusMessage = failed.isEmpty ? nil : failed.joined(separator: "\n")
                                }
                            }
                        } label: { Image(systemName: "play.fill") }
                            .buttonStyle(.borderless).disabled(a.workspace == nil)
                    }
                }
            }
            if let statusMessage {
                Text(statusMessage).font(.caption2).foregroundStyle(.orange)
            }
            Divider()
            Button("Quit FocusDeck") { NSApplication.shared.terminate(nil) }.buttonStyle(.plain)
        }.padding(14).frame(width: 280)
    }
}
