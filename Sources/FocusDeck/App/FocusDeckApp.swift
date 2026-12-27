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
            WeekTemplate.self, TemplateActivity.self, ActivitySession.self,
            UserProfile.self,
            MonthlyPlan.self, MonthlyObjective.self, MonthlyEvent.self, MonthlyReview.self
        )
    }()
    @AppStorage("accentHex") private var accentHex = Theme.accents[0]
    @AppStorage("appearanceMode") private var appearanceMode = "dark"
    private let onboarding = OnboardingState.shared

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case "light": .light
        case "system": nil
        default: .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if onboarding.isPreviewMode {
                    PreviewDashboardView(
                        onExit: {
                            withAnimation(Theme.spring) { onboarding.isPreviewMode = false }
                        },
                        onStartSetup: {
                            withAnimation(Theme.spring) {
                                onboarding.isPreviewMode = false
                                onboarding.currentStep = .conceptIntroduction
                            }
                        }
                    )
                } else if !onboarding.isCompleted {
                    OnboardingView {
                        WidgetSyncService.sync(in: container.mainContext, forceReload: true)
                    }
                } else {
                    RootView()
                }
            }
            .tint(Color(hex: accentHex))
            .preferredColorScheme(preferredScheme)
            .onAppear {
                recoverOrphanedSessions(in: container.mainContext)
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

    private func recoverOrphanedSessions(in ctx: ModelContext) {
        let openSessions = ((try? ctx.fetch(FetchDescriptor<ActivitySession>())) ?? [])
            .filter { $0.endedAt == nil }
        guard !openSessions.isEmpty else { return }
        for session in openSessions where FocusTimer.shared.activeSession?.id != session.id {
            session.endedAt = .now
        }
        try? ctx.save()
    }
}
