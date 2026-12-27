import SwiftUI
import SwiftData
import FocusDeckShared

enum Section: String, CaseIterable, Identifiable {
    case home = "Home"
    case activities = "Activities"
    case planning = "Planning"
    case history = "History"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .activities: "folder.fill"
        case .planning: "calendar"
        case .history: "chart.xyaxis.line"
        }
    }
}

struct RootView: View {
    @Query(sort: \Activity.title) private var allActivities: [Activity]
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @Environment(\.modelContext) private var ctx

    @State private var section: Section = .home
    @State private var selectedActivity: Activity?
    @State private var detailReturnLabel = "Home"
    @State private var showCommandPalette = false
    @State private var showQuickCapture = false
    @State private var showSettings = false
    @State private var creatingActivity = false
    @State private var showFreeLauncher = false
    @State private var plannerInitialWeek: Date?

    private let router = WidgetDeepLinkRouter.shared

    var body: some View {
        ZStack {
            DotGridBackground()

            HStack(spacing: 0) {
                sidebar
                    .frame(width: 196)
                    .background(Theme.surface.opacity(0.62))
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(Theme.stroke).frame(width: 1)
                    }

                Group {
                    if let a = selectedActivity {
                        ActivityDetailView(activity: a, backLabel: detailReturnLabel) {
                            withAnimation(Theme.spring) { selectedActivity = nil }
                        }
                    } else {
                        switch section {
                        case .home:
                            HomeView(
                                onSelect: { a in
                                    detailReturnLabel = "Home"
                                    withAnimation(Theme.spring) { selectedActivity = a }
                                },
                                onQuickCapture: { showQuickCapture = true },
                                onOpenCommandPalette: { withAnimation(Theme.spring) { showCommandPalette = true } },
                                onOpenSettings: { showSettings = true }
                            )
                        case .activities:
                            ActivitiesView { a in
                                detailReturnLabel = "Activities"
                                withAnimation(Theme.spring) { selectedActivity = a }
                            }
                        case .planning:
                            PlanningSectionView(
                                initialWeekStart: plannerInitialWeek,
                                onOpenActivity: { a in
                                    detailReturnLabel = "Planning"
                                    withAnimation(Theme.spring) { selectedActivity = a }
                                }
                            )
                        case .history:
                            HistoryView()
                        }
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.99)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if showCommandPalette {
                CommandPaletteView(
                    isPresented: $showCommandPalette,
                    onNavigate: { target in
                        withAnimation(Theme.spring) {
                            section = target
                            selectedActivity = nil
                        }
                    },
                    onOpenActivity: { activity in
                        detailReturnLabel = section.rawValue
                        withAnimation(Theme.spring) { selectedActivity = activity }
                    },
                    onQuickCapture: { showQuickCapture = true },
                    onNewActivity: { creatingActivity = true },
                    onOpenSettings: { showSettings = true }
                )
                .transition(.opacity)
            }
        }
        // Hidden shortcut trigger for Command+K
        .background {
            Button("") {
                withAnimation(Theme.spring) { showCommandPalette.toggle() }
            }
            .keyboardShortcut("k", modifiers: .command)
            .opacity(0)
        }
        .sheet(isPresented: $showQuickCapture) { QuickCaptureSheet() }
        .sheet(isPresented: $creatingActivity) { ActivityEditor(activity: nil) }
        .sheet(isPresented: $showFreeLauncher) {
            FreeActivityLauncherSheet(
                onLaunch: { activity, trackSession in
                    Task {
                        _ = await ActivityRunner.launch(
                            activity,
                            source: .free,
                            modelContext: trackSession ? ctx : nil
                        )
                        WidgetSyncService.scheduleSync(in: ctx)
                    }
                },
                onOpenWorkspace: { activity in
                    detailReturnLabel = section.rawValue
                    withAnimation(Theme.spring) { selectedActivity = activity }
                }
            )
        }
        .onAppear {
            if let pending = router.consume() {
                handleDeepLink(pending)
            }
        }
        .onChange(of: router.pendingLink) { _, newLink in
            guard newLink != nil, let link = router.consume() else { return }
            handleDeepLink(link)
        }
        .sheet(isPresented: $showSettings) {
            VStack(spacing: 0) {
                SettingsView()
                Divider().overlay(Theme.stroke)
                HStack {
                    Spacer()
                    Button("Done") { showSettings = false }.buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .frame(width: 680, height: 560)
            .background(Theme.bg)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.25))
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.caption.bold())
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: 26, height: 26)
                Text("FocusDeck")
                    .font(.callout.weight(.bold))
            }
            .padding(.horizontal, 10)
            .padding(.top, 26)
            .padding(.bottom, 14)

            ForEach(Section.allCases) { s in
                let isActive = (selectedActivity == nil && section == s)
                Button {
                    withAnimation(Theme.spring) {
                        section = s
                        selectedActivity = nil
                    }
                } label: {
                    Label(s.rawValue, systemImage: s.symbol)
                        .font(.callout.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            isActive ? Color.accentColor.opacity(0.18) : .clear,
                            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(isActive ? Color.accentColor.opacity(0.32) : .clear, lineWidth: 1)
                        )
                        .foregroundStyle(isActive ? Color.white : Theme.textDim)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if let profile = profiles.first {
                Button {
                    showSettings = true
                } label: {
                    HStack(spacing: 9) {
                        ProfileAvatarView(
                            name: profile.name,
                            avatarKind: profile.avatarKind,
                            avatarPreset: profile.avatarPreset,
                            avatarFilename: profile.avatarFilename,
                            size: 26
                        )
                        VStack(alignment: .leading, spacing: 0) {
                            Text(profile.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Text("@\(profile.username)")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Theme.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(Theme.stroke).padding(.vertical, 6)

            // Global actions
            Button {
                withAnimation(Theme.spring) { showCommandPalette = true }
            } label: {
                HStack {
                    Label("Search", systemImage: "magnifyingglass")
                    Spacer()
                    Text("⌘K").font(.caption2.bold()).foregroundStyle(Theme.textMuted)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.textDim)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke))
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button { showQuickCapture = true } label: {
                    Image(systemName: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Theme.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quick capture")
                .help("Quick capture")

                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Theme.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .help("Settings")
            }
            .foregroundStyle(Theme.textDim)
        }
        .padding(14)
    }

    private func handleDeepLink(_ link: WidgetDeepLink) {
        withAnimation(Theme.spring) {
            switch link {
            case .home:
                section = .home
                selectedActivity = nil
            case .planning(let weekStart):
                plannerInitialWeek = weekStart
                section = .planning
                selectedActivity = nil
            case .activity(let id):
                if let match = allActivities.first(where: { $0.id == id }) {
                    detailReturnLabel = section.rawValue
                    selectedActivity = match
                } else {
                    section = .activities
                    selectedActivity = nil
                }
            case .freeLaunch:
                section = .home
                selectedActivity = nil
                showFreeLauncher = true
            }
        }
    }
}
