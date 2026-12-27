import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import FocusDeckShared

struct SettingsView: View {
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @Environment(\.modelContext) private var ctx

    @AppStorage(DesktopManager.launchInNewDesktopKey) private var launchInNewDesktop = true
    @AppStorage(Week.weekStartKey) private var weekStartWeekday = 2
    @AppStorage("defaultTimerMinutes") private var defaultTimerMinutes = 25
    @AppStorage(AppearanceSettings.themeModeKey) private var themeModeRaw = ThemeMode.system.rawValue
    @AppStorage(AppearanceSettings.accentHexKey) private var accentHex = "#A78BFA"
    @AppStorage(AppearanceSettings.gradientsEnabledKey) private var gradientsEnabled = true
    @AppStorage(AppearanceSettings.reduceTransparencyKey) private var reduceTransparency = false
    @AppStorage(NavigationHistoryCoordinator.trackpadGesturesKey) private var trackpadGesturesEnabled = true

    private let appearance = AppearanceSettings.shared
    private let nav = NavigationHistoryCoordinator.shared
    private let notifications = NotificationService.shared

    @State private var hasAccessibility = false
    @State private var editName = ""
    @State private var editUsername = ""
    @State private var avatarKind: AvatarKind = .initials
    @State private var avatarPreset = AvatarLibrary.presets[0].id
    @State private var pickedImage: NSImage?
    @State private var existingFilename: String?
    @State private var profileMessage: String?
    @State private var profileError: String?
    @State private var dataMessage: String?
    @State private var confirmReset = false
    @State private var widgetSyncMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Settings").font(.system(size: 26, weight: .bold, design: .rounded))

                profileSection
                appearanceSection
                navigationSection
                generalSection
                planningSection
                timerSection
                notificationsSection
                widgetsSection
                dataSection
                aboutSection
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            loadProfile()
            hasAccessibility = DesktopManager.hasAccessibilityPermission
        }
        .confirmationDialog(
            "Reset all local FocusDeck data?",
            isPresented: $confirmReset,
            titleVisibility: .visible
        ) {
            Button("Reset activities & plans", role: .destructive) {
                DataExportService.resetAllData(in: ctx, includeProfile: false)
                dataMessage = "All activities, workspaces, plans, and sessions were removed."
            }
            Button("Reset everything including profile", role: .destructive) {
                DataExportService.resetAllData(in: ctx, includeProfile: true)
                OnboardingState.shared.reset()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone. Consider exporting a JSON backup first.")
        }
    }

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Profile").font(.headline)
            HStack(spacing: 14) {
                ProfileAvatarView(
                    name: editName,
                    avatarKind: avatarKind,
                    avatarPreset: avatarPreset,
                    avatarFilename: existingFilename,
                    previewImage: pickedImage,
                    size: 52
                )
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Button("Choose image…") { pickProfileImage() }
                            .controlSize(.small)
                        Button("Initials") {
                            avatarKind = .initials
                            pickedImage = nil
                        }
                        .controlSize(.small)
                    }
                    HStack(spacing: 6) {
                        ForEach(AvatarLibrary.presets) { preset in
                            Button {
                                avatarKind = .abstract
                                avatarPreset = preset.id
                                pickedImage = nil
                            } label: {
                                ZStack {
                                    Circle().fill(LinearGradient(colors: preset.colors.map(Color.init(hex:)), startPoint: .topLeading, endPoint: .bottomTrailing))
                                    Image(systemName: preset.symbol).font(.system(size: 9)).foregroundStyle(.white)
                                }
                                .frame(width: 22, height: 22)
                                .overlay(Circle().stroke(Theme.textPrimary, lineWidth: avatarKind == .abstract && avatarPreset == preset.id ? 2 : 0))
                            }
                            .buttonStyle(.plain)
                            .help(preset.label)
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                TextField("Display name", text: $editName)
                TextField("Username", text: $editUsername)
            }
            .textFieldStyle(.roundedBorder)

            HStack {
                if let profileError {
                    Text(profileError).font(.caption).foregroundStyle(.orange)
                } else if let profileMessage {
                    Text(profileMessage).font(.caption).foregroundStyle(.green)
                }
                Spacer()
                Button("Save profile", action: saveProfile)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Appearance").font(.headline)

            Picker("Theme", selection: $themeModeRaw) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.label).tag(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)
            .onChange(of: themeModeRaw) { _, newValue in
                appearance.themeMode = ThemeMode(rawValue: newValue) ?? .system
            }

            HStack(spacing: 10) {
                Text("Accent").font(.caption).foregroundStyle(Theme.textDim)
                ForEach(AppearanceSettings.presetAccents, id: \.hex) { preset in
                    Circle()
                        .fill(Color(hex: preset.hex))
                        .frame(width: 24, height: 24)
                        .overlay(
                            Circle().stroke(
                                Theme.textPrimary,
                                lineWidth: accentHex.uppercased() == preset.hex.uppercased() ? 2 : 0
                            )
                        )
                        .onTapGesture {
                            accentHex = preset.hex
                            appearance.accentHex = preset.hex
                        }
                        .help(preset.name)
                }
            }

            Toggle("Enable gradients & ambient glow", isOn: $gradientsEnabled)
                .onChange(of: gradientsEnabled) { _, newValue in
                    appearance.gradientsEnabled = newValue
                }

            Toggle("Reduce surface transparency", isOn: $reduceTransparency)
                .onChange(of: reduceTransparency) { _, newValue in
                    appearance.reduceTransparency = newValue
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var navigationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Navigation").font(.headline)
            Toggle("Two-finger horizontal swipe for Back / Forward", isOn: $trackpadGesturesEnabled)
                .onChange(of: trackpadGesturesEnabled) { _, newValue in
                    nav.trackpadGesturesEnabled = newValue
                }
            Text("Use ⌘[ and ⌘] or the sidebar arrow buttons to navigate history.")
                .font(.caption)
                .foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("General & Workspaces").font(.headline)
            Toggle("Create a new Desktop when launching a workspace", isOn: $launchInNewDesktop)
            HStack {
                Label(
                    hasAccessibility ? "Accessibility permission granted" : "Accessibility permission required for new Desktop creation",
                    systemImage: hasAccessibility ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(hasAccessibility ? .green : .orange)
                Spacer()
                if !hasAccessibility {
                    Button("Grant Access") {
                        DesktopManager.requestAccessibilityPermission()
                        DesktopManager.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
                Button("Refresh") { hasAccessibility = DesktopManager.hasAccessibilityPermission }
                    .controlSize(.small)
            }
            HStack {
                Button("Replay onboarding") {
                    OnboardingState.shared.reset()
                }
                .controlSize(.small)
                Button("Explore preview") {
                    OnboardingState.shared.isPreviewMode = true
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var planningSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Planning preferences").font(.headline)
            Picker("Week starts on", selection: $weekStartWeekday) {
                Text("Monday").tag(2)
                Text("Sunday").tag(1)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var timerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Timer preferences").font(.headline)
            Stepper("Default focus duration: \(defaultTimerMinutes) min", value: $defaultTimerMinutes, in: 5...180, step: 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notifications").font(.headline)
            Toggle("Enable activity reminders", isOn: Binding(
                get: { notifications.isEnabled },
                set: { newValue in
                    Task { await notifications.setEnabled(newValue) }
                }
            ))
            if let err = notifications.lastError {
                Text(err).font(.caption).foregroundStyle(.orange)
            } else {
                Text("Optional. Permission is only requested when you turn reminders on.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var widgetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Widgets").font(.headline)
            HStack {
                Text("App Group: \(WidgetSnapshotStore.appGroupID)")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                Spacer()
                Button("Sync Widgets Now") {
                    WidgetSyncService.sync(in: ctx, forceReload: true)
                    widgetSyncMessage = "Snapshot synced."
                }
                .controlSize(.small)
            }
            if let widgetSyncMessage {
                Text(widgetSyncMessage).font(.caption).foregroundStyle(.green)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Data management").font(.headline)
            HStack(spacing: 10) {
                Button("Export backup (JSON)…") {
                    dataMessage = DataExportService.exportBackup(from: ctx) ?? "Backup saved."
                }
                Button("Reset local data…", role: .destructive) {
                    confirmReset = true
                }
            }
            if let dataMessage {
                Text(dataMessage).font(.caption).foregroundStyle(Theme.textDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("About FocusDeck").font(.headline)
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            Text("Version \(version) · Native macOS, offline-first, local SwiftData storage.")
                .font(.caption)
                .foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func loadProfile() {
        guard let p = profiles.first else { return }
        editName = p.name
        editUsername = p.username
        avatarKind = p.avatarKind
        avatarPreset = p.avatarPreset ?? AvatarLibrary.presets[0].id
        existingFilename = p.avatarFilename
    }

    private func pickProfileImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        pickedImage = img
        avatarKind = .image
    }

    private func saveProfile() {
        profileError = nil
        profileMessage = nil
        let existing = profiles.first
        if let err = ProfileService.validate(
            name: editName,
            username: editUsername,
            excludingProfileID: existing?.id,
            in: ctx
        ) {
            profileError = err.localizedDescription
            return
        }

        let cleanName = ProfileService.normalizedName(editName)
        let cleanUsername = ProfileService.normalizedUsername(editUsername)
        let profile = existing ?? {
            let p = UserProfile(name: cleanName, username: cleanUsername)
            ctx.insert(p)
            return p
        }()
        profile.name = cleanName
        profile.username = cleanUsername
        profile.avatarKind = avatarKind
        profile.avatarPreset = avatarKind == .abstract ? avatarPreset : nil
        profile.updatedAt = .now

        if avatarKind == .image, let pickedImage {
            if let old = profile.avatarFilename { AvatarStorage.deleteImage(filename: old) }
            if let saved = AvatarStorage.saveImage(pickedImage, profileID: profile.id) {
                profile.avatarFilename = saved
                existingFilename = saved
            }
        } else if avatarKind != .image {
            if let old = profile.avatarFilename { AvatarStorage.deleteImage(filename: old) }
            profile.avatarFilename = nil
            existingFilename = nil
        }

        try? ctx.save()
        WidgetSyncService.sync(in: ctx, forceReload: true)
        profileMessage = "Profile saved."
    }
}
