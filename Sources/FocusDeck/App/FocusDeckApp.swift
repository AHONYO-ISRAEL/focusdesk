import AppKit
import CoreData
import SwiftUI
import SwiftData
import FocusDeckShared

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
    @Environment(\.scenePhase) private var scenePhase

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
                .onAppear {
                    WidgetSyncService.reconcilePendingToggles(in: container.mainContext)
                    WidgetSyncService.sync(in: container.mainContext, forceReload: true)
                }
                .onOpenURL { url in
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    WidgetDeepLinkRouter.shared.handle(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        WidgetSyncService.reconcilePendingToggles(in: container.mainContext)
                        WidgetSyncService.sync(in: container.mainContext)
                    } else if phase == .background || phase == .inactive {
                        WidgetSyncService.sync(in: container.mainContext)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave)) { _ in
                    WidgetSyncService.scheduleSync(in: container.mainContext)
                }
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
