import SwiftUI
import AppKit

@MainActor @Observable final class FocusTimer {
    static let shared = FocusTimer()
    var title: String?
    var total = 0
    var remaining = 0
    var running = false
    var hex = "#7C9CFF"
    private var job: Task<Void, Never>?

    var progress: Double { total == 0 ? 0 : 1 - Double(remaining) / Double(total) }
    var label: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }

    func start(title: String, minutes: Int, hex: String) {
        stop()
        self.title = title; self.hex = hex; total = minutes * 60; remaining = total; running = true
        job = Task { [weak self] in
            while let self, self.remaining > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if self.running { self.remaining -= 1 }
            }
            if let self, self.remaining == 0, !Task.isCancelled { NSSound.beep(); self.running = false }
        }
    }
    func toggle() { running.toggle() }
    func stop() { job?.cancel(); title = nil; total = 0; remaining = 0; running = false }
}

@MainActor enum ActivityRunner {
    static func launch(_ a: Activity) async -> [LaunchResult] {
        guard let ws = a.workspace else { return [] }
        let results = await WorkspaceLauncher().launch(ws, onNewDesktop: DesktopManager.launchInNewDesktop)
        let desktopFailed = results.contains { $0.name == "New desktop" && $0.error != nil }
        if !desktopFailed, a.autoStartTimer, a.timerMinutes > 0 {
            FocusTimer.shared.start(title: a.title, minutes: a.timerMinutes, hex: a.accentHex ?? "#7C9CFF")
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
