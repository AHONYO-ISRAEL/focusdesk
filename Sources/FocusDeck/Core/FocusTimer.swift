import SwiftUI
import SwiftData
import AppKit

@MainActor @Observable final class FocusTimer {
    static let shared = FocusTimer()
    var title: String?
    var total = 0
    var remaining = 0
    var running = false
    var hex = Theme.primaryHex
    var activeSession: ActivitySession?
    private var job: Task<Void, Never>?

    var progress: Double { total == 0 ? 0 : 1 - Double(remaining) / Double(total) }
    var label: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }

    func start(title: String, minutes: Int, hex: String, session: ActivitySession? = nil) {
        stop()
        self.title = title; self.hex = hex; total = minutes * 60; remaining = total; running = true
        self.activeSession = session
        job = Task { [weak self] in
            while let self, self.remaining > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if self.running { self.remaining -= 1 }
            }
            if let self, self.remaining == 0, !Task.isCancelled {
                NSSound.beep()
                self.running = false
                self.activeSession?.endedAt = .now
                self.activeSession = nil
            }
        }
    }
    func toggle() { running.toggle() }
    func stop() {
        job?.cancel()
        if let s = activeSession, s.endedAt == nil { s.endedAt = .now }
        activeSession = nil
        title = nil; total = 0; remaining = 0; running = false
    }
}

@MainActor enum ActivityRunner {
    static func launch(
        _ a: Activity,
        source: SessionSource = .scheduled,
        weeklyActivityID: UUID? = nil,
        modelContext: ModelContext? = nil
    ) async -> [LaunchResult] {
        guard let ws = a.workspace else { return [] }
        let results = await WorkspaceLauncher().launch(ws, onNewDesktop: DesktopManager.launchInNewDesktop)
        let desktopFailed = results.contains { $0.name == "New desktop" && $0.error != nil }
        if !desktopFailed {
            a.lastOpenedAt = .now
            var session: ActivitySession?
            if let ctx = modelContext {
                let s = ActivitySession(activity: a, source: source, weeklyActivityID: weeklyActivityID)
                ctx.insert(s)
                session = s
                try? ctx.save()
            }
            if a.autoStartTimer, a.timerMinutes > 0 {
                FocusTimer.shared.start(title: a.title, minutes: a.timerMinutes, hex: a.accentHex ?? Theme.primaryHex, session: session)
            }
        }
        return results
    }
}

struct TimerCard: View {
    private let t = FocusTimer.shared
    var body: some View {
        let tint = Color(hex: t.hex)
        HStack(spacing: 14) {
            ZStack {
                ProgressRing(value: t.title == nil ? 0 : t.progress, color: tint, lineWidth: 5)
                Image(systemName: "timer").foregroundStyle(tint)
            }.frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title ?? "No timer running").font(.callout.weight(.medium))
                if t.title != nil { Text(t.label).font(.system(.title3, design: .rounded).monospacedDigit().bold()) }
                else { Text("Start one from an activity").font(.caption).foregroundStyle(Theme.textDim) }
            }
            Spacer()
            if t.title != nil {
                Button { t.toggle() } label: { Image(systemName: t.running ? "pause.fill" : "play.fill") }.buttonStyle(.borderless)
                Button { t.stop() } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
            }
        }.card(tint: tint)
    }
}
