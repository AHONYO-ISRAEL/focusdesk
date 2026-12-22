import AppKit
import SwiftUI
import SwiftData

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first(where: { $0.isVisible && $0.canBecomeKey && $0.canBecomeMain }) {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }
}

@main struct FocusDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer = {
        try! ModelContainer(
            for: Activity.self, TaskItem.self, Workspace.self, Resource.self,
            WeeklyPlan.self, WeeklyActivity.self, WeeklyTask.self,
            WeekTemplate.self, TemplateActivity.self, ActivitySession.self
        )
    }()
    @AppStorage("accentHex") private var accentHex = Theme.accents[0]

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Color(hex: accentHex))
                .preferredColorScheme(.dark)
                .onAppear { SampleData.seedIfNeeded(container.mainContext) }
                .frame(minWidth: 860, minHeight: 560)
        }
        .modelContainer(container)
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra("FocusDeck", systemImage: "square.stack.3d.up.fill") {
            MenuBarView().modelContainer(container)
        }
        .menuBarExtraStyle(.window)
    }
}
