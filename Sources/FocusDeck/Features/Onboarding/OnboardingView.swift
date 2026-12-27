import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct OnboardingView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @Query(sort: \Activity.createdAt) private var activities: [Activity]

    private let state = OnboardingState.shared
    var onFinished: () -> Void

    // Profile draft
    @State private var profileName = ""
    @State private var profileUsername = ""
    @State private var avatarKind: AvatarKind = .initials
    @State private var avatarPreset = AvatarLibrary.presets[0].id
    @State private var pickedImage: NSImage?
    @State private var existingAvatarFilename: String?
    @State private var profileError: String?

    // Activity draft
    @State private var actTitle = ""
    @State private var actDesc = ""
    @State private var actIcon = "star.fill"
    @State private var actHex = Theme.accents[0]
    private let icons = ["star.fill", "hammer.fill", "chart.xyaxis.line", "cube.fill", "book.fill", "paintbrush.fill", "music.note", "dumbbell.fill", "brain.head.profile", "camera.fill", "leaf.fill", "bolt.fill"]

    // Planning draft
    @State private var planActivityID: UUID?
    @State private var planDays: Set<Weekday> = [.monday, .wednesday, .friday]
    @State private var planTaskTitle = ""
    @State private var planSavedMessage: String?

    // Workspace draft
    @State private var wsActivityID: UUID?
    @State private var wsName = ""
    @State private var wsURL = ""
    @State private var wsSavedMessage: String?

    var body: some View {
        ZStack {
            DotGridBackground()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 28)
                    .padding(.top, 20)
                    .padding(.bottom, 10)

                Spacer(minLength: 8)

                Group {
                    switch state.currentStep {
                    case .welcome: welcomeStep
                    case .conceptIntroduction: conceptStep
                    case .profileSetup: profileStep
                    case .activitySetup: activityStep
                    case .planningSetup: planningStep
                    case .workspaceSetup: workspaceStep
                    case .completion: completionStep
                    }
                }
                .frame(maxWidth: 640)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))

                Spacer(minLength: 8)

                bottomBar
                    .padding(.horizontal, 28)
                    .padding(.bottom, 24)
            }
        }
        .onAppear(perform: loadExistingProfile)
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack {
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

            Spacer()

            // Step dots
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases) { step in
                    Capsule()
                        .fill(step == state.currentStep ? Color.accentColor : (step.index < state.currentStep.index ? Color.accentColor.opacity(0.45) : Color.white.opacity(0.14)))
                        .frame(width: step == state.currentStep ? 20 : 6, height: 6)
                        .animation(Theme.spring, value: state.currentStep)
                }
            }

            Spacer()

            Button("Exit") {
                state.exitWithoutCompleting()
                onFinished()
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(Theme.textDim)
        }
    }

    private var bottomBar: some View {
        HStack {
            if state.currentStep != .welcome {
                Button {
                    withAnimation(Theme.spring) { state.goBack() }
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.bordered)
            } else {
                Spacer().frame(width: 72)
            }

            Spacer()

            if state.currentStep.isOptional {
                Button("Skip for now") {
                    withAnimation(Theme.spring) { state.goNext() }
                }
                .buttonStyle(.plain)
                .font(.callout)
                .foregroundStyle(Theme.textDim)
                .padding(.trailing, 10)
            }

            switch state.currentStep {
            case .welcome:
                EmptyView()
            case .profileSetup:
                Button("Continue") {
                    if saveProfile() {
                        withAnimation(Theme.spring) { state.goNext() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            case .completion:
                Button("Enter FocusDeck") {
                    state.complete()
                    WidgetSyncService.sync(in: ctx, forceReload: true)
                    onFinished()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            default:
                Button("Continue") {
                    withAnimation(Theme.spring) { state.goNext() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    // MARK: - Steps

    private var welcomeStep: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color.accentColor.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 90))
                    .frame(width: 170, height: 170)
                Circle()
                    .fill(Theme.surface.opacity(0.9))
                    .overlay(Circle().stroke(Color.accentColor.opacity(0.5), lineWidth: 1.5))
                    .frame(width: 88, height: 88)
                Image(systemName: "sparkles")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(spacing: 10) {
                Text("A space for the things\nthat move you forward.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Text("Local-first, calm, and built around your activities, your week, and the workspaces you need to start.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 12) {
                Button {
                    withAnimation(Theme.spring) { state.goNext() }
                } label: {
                    Text("Get started").padding(.horizontal, 14)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    withAnimation(Theme.spring) { state.isPreviewMode = true }
                } label: {
                    Label("Explore preview", systemImage: "eye")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.top, 6)
        }
    }

    private var conceptStep: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("Your activities. Your week. Your workspace.")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Text("Three simple building blocks that stay out of your way.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }

            HStack(spacing: 14) {
                conceptCard(
                    icon: "folder.fill",
                    color: "#A78BFA",
                    title: "Activities",
                    body: "Things you want to make progress on — projects, learning, or creative practice."
                )
                conceptCard(
                    icon: "calendar",
                    color: "#22D3EE",
                    title: "Planning",
                    body: "Optionally choose when you want to work on activities during the week."
                )
                conceptCard(
                    icon: "square.stack.3d.up.fill",
                    color: "#F472B6",
                    title: "Workspaces",
                    body: "Apps, folders, websites, notes, and tools ready to launch when you are."
                )
            }
        }
    }

    private func conceptCard(icon: String, color: String, title: String, body: String) -> some View {
        let tint = Color(hex: color)
        return VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.20))
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)
            Text(title).font(.headline)
            Text(body).font(.caption).foregroundStyle(Theme.textDim)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 165, alignment: .topLeading)
        .card(tint: tint)
    }

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Let's make this space yours.")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("A few details before you get started. Stored locally — no account required.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }

            HStack(spacing: 18) {
                ProfileAvatarView(
                    name: profileName,
                    avatarKind: avatarKind,
                    avatarPreset: avatarPreset,
                    avatarFilename: existingAvatarFilename,
                    previewImage: pickedImage,
                    size: 76
                )

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button("Choose image…") { pickProfileImage() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        Button("Use initials") {
                            avatarKind = .initials
                            pickedImage = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    HStack(spacing: 8) {
                        ForEach(AvatarLibrary.presets) { preset in
                            Button {
                                avatarKind = .abstract
                                avatarPreset = preset.id
                                pickedImage = nil
                            } label: {
                                ZStack {
                                    Circle().fill(LinearGradient(colors: preset.colors.map(Color.init(hex:)), startPoint: .topLeading, endPoint: .bottomTrailing))
                                    Image(systemName: preset.symbol).font(.caption2).foregroundStyle(.white)
                                }
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(.white, lineWidth: avatarKind == .abstract && avatarPreset == preset.id ? 2 : 0))
                            }
                            .buttonStyle(.plain)
                            .help(preset.label)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Display name").font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                    TextField("Your name", text: $profileName)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: profileName) { _, _ in profileError = nil }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Username").font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                    TextField("Letters, numbers, and underscores", text: $profileUsername)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: profileUsername) { _, _ in profileError = nil }
                }

                if let profileError {
                    Label(profileError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .card()
        }
    }

    private var activityStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("What would you like to make progress on?")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Add as many activities as you like, or skip and create them later.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }

            VStack(alignment: .leading, spacing: 12) {
                TextField("Activity name", text: $actTitle)
                    .textFieldStyle(.roundedBorder)
                TextField("Short description (optional)", text: $actDesc)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    ForEach(icons, id: \.self) { i in
                        Image(systemName: i)
                            .frame(width: 28, height: 28)
                            .background(actIcon == i ? Color(hex: actHex).opacity(0.3) : .clear, in: Circle())
                            .onTapGesture { actIcon = i }
                    }
                }

                HStack {
                    ForEach(Theme.accents, id: \.self) { h in
                        Circle().fill(Color(hex: h)).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white, lineWidth: actHex == h ? 2 : 0))
                            .onTapGesture { actHex = h }
                    }
                    Spacer()
                    Button("Add activity") { addActivity() }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: actHex))
                        .disabled(actTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .card()

            if !activities.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(activities) { a in
                            let tint = Color(hex: a.accentHex ?? Theme.primaryHex)
                            HStack(spacing: 8) {
                                Image(systemName: a.icon ?? "folder.fill").foregroundStyle(tint)
                                Text(a.title).font(.callout.weight(.medium))
                                Button {
                                    ctx.delete(a)
                                    try? ctx.save()
                                } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(tint.opacity(0.14), in: Capsule())
                            .overlay(Capsule().stroke(tint.opacity(0.35)))
                        }
                    }
                }
            }
        }
    }

    private var planningStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Give your activities a place in your week.")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Optional. Skip this step and no weekly plan will be created.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }

            if activities.isEmpty {
                VStack(spacing: 8) {
                    Text("No activities created yet.")
                        .font(.callout.weight(.medium))
                    Text("Go back to add an activity, or skip for now and plan anytime.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, minHeight: 140)
                .card()
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Activity", selection: $planActivityID) {
                        ForEach(activities) { a in
                            Text(a.title).tag(Optional(a.id))
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(Weekday.allCases) { day in
                            let on = planDays.contains(day)
                            Button {
                                if on { planDays.remove(day) } else { planDays.insert(day) }
                            } label: {
                                Text(day.shortLabel)
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(on ? Color.accentColor.opacity(0.28) : Theme.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.accentColor : Theme.stroke))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    TextField("First weekly task (optional)", text: $planTaskTitle)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        if let planSavedMessage {
                            Label(planSavedMessage, systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        Button("Schedule activity") { scheduleSelectedActivity() }
                            .buttonStyle(.borderedProminent)
                            .disabled(planActivityID == nil || planDays.isEmpty)
                    }
                }
                .card()
                .onAppear {
                    if planActivityID == nil { planActivityID = activities.first?.id }
                }
            }
        }
    }

    private var workspaceStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Make starting easier.")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Optional. Attach a workspace with apps, folders, or websites to launch together.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
            }

            if activities.isEmpty {
                VStack(spacing: 8) {
                    Text("No activities created yet.")
                        .font(.callout.weight(.medium))
                    Text("You can create workspaces anytime from an activity's detail screen.")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, minHeight: 140)
                .card()
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Activity", selection: $wsActivityID) {
                        ForEach(activities) { a in Text(a.title).tag(Optional(a.id)) }
                    }
                    .onChange(of: wsActivityID) { _, id in
                        if let act = activities.first(where: { $0.id == id }) {
                            wsName = act.workspace?.name ?? act.title
                        }
                    }

                    TextField("Workspace name", text: $wsName)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 8) {
                        Button("Add app…") { addWorkspaceApp() }
                        Button("Add folder…") { addWorkspaceFolder() }
                    }

                    HStack {
                        TextField("Add website URL (optional)", text: $wsURL)
                            .textFieldStyle(.roundedBorder)
                        Button("Add URL") { addWorkspaceURL() }
                            .disabled(wsURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if let wsSavedMessage {
                        Label(wsSavedMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                .card()
                .onAppear {
                    if wsActivityID == nil {
                        wsActivityID = activities.first?.id
                        wsName = activities.first?.workspace?.name ?? activities.first?.title ?? ""
                    }
                }
            }
        }
    }

    private var completionStep: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "#5EEAD4").opacity(0.28), .clear], center: .center, startRadius: 10, endRadius: 85))
                    .frame(width: 160, height: 160)
                ProfileAvatarView(
                    name: profileName,
                    avatarKind: avatarKind,
                    avatarPreset: avatarPreset,
                    avatarFilename: existingAvatarFilename,
                    previewImage: pickedImage,
                    size: 76
                )
            }

            VStack(spacing: 8) {
                Text("Your space is ready.")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text(activities.isEmpty
                     ? "Start fresh from Home — create activities, plan your week, or launch workspaces whenever you're ready."
                     : "You're set up with \(activities.count) \(activities.count == 1 ? "activity" : "activities"). Everything stays local on your Mac.")
                    .font(.callout)
                    .foregroundStyle(Theme.textDim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
        }
    }

    // MARK: - Helpers

    private func loadExistingProfile() {
        guard let existing = profiles.first else { return }
        profileName = existing.name
        profileUsername = existing.username
        avatarKind = existing.avatarKind
        avatarPreset = existing.avatarPreset ?? AvatarLibrary.presets[0].id
        existingAvatarFilename = existing.avatarFilename
    }

    private func pickProfileImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        pickedImage = img
        avatarKind = .image
    }

    private func saveProfile() -> Bool {
        let existing = profiles.first
        if let err = ProfileService.validate(
            name: profileName,
            username: profileUsername,
            excludingProfileID: existing?.id,
            in: ctx
        ) {
            profileError = err.localizedDescription
            return false
        }

        let cleanName = ProfileService.normalizedName(profileName)
        let cleanUsername = ProfileService.normalizedUsername(profileUsername)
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
                existingAvatarFilename = saved
            }
        } else if avatarKind != .image {
            if let old = profile.avatarFilename { AvatarStorage.deleteImage(filename: old) }
            profile.avatarFilename = nil
            existingAvatarFilename = nil
        }

        try? ctx.save()
        return true
    }

    private func addActivity() {
        let trimmed = actTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let desc = actDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = Activity(title: trimmed, category: nil, icon: actIcon, accentHex: actHex, objective: desc.isEmpty ? nil : desc)
        ctx.insert(a)
        try? ctx.save()
        actTitle = ""
        actDesc = ""
        if planActivityID == nil { planActivityID = a.id }
        if wsActivityID == nil { wsActivityID = a.id; wsName = a.title }
    }

    private func scheduleSelectedActivity() {
        guard let id = planActivityID, let activity = activities.first(where: { $0.id == id }), !planDays.isEmpty else { return }
        let plan = Week.ensurePlan(for: Week.start, in: ctx)
        let conn = plan.connections.first(where: { $0.activity?.id == activity.id }) ?? {
            let c = WeeklyActivity(weeklyPlan: plan, activity: activity, selectedDays: Array(planDays).sorted())
            ctx.insert(c)
            plan.connections.append(c)
            return c
        }()
        conn.selectedDays = Array(planDays).sorted()
        let taskTrimmed = planTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !taskTrimmed.isEmpty {
            let t = WeeklyTask(title: taskTrimmed)
            t.weeklyActivity = conn
            ctx.insert(t)
        }
        plan.updatedAt = .now
        try? ctx.save()
        planTaskTitle = ""
        planSavedMessage = "Scheduled \(activity.title)"
    }

    private func ensureOnboardingWorkspace() -> Workspace? {
        guard let id = wsActivityID, let activity = activities.first(where: { $0.id == id }) else { return nil }
        let ws = activity.workspace ?? {
            let w = Workspace(name: wsName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? activity.title : wsName)
            ctx.insert(w)
            activity.workspace = w
            return w
        }()
        let trimmedName = wsName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty { ws.name = trimmedName }
        ws.updatedAt = .now
        return ws
    }

    private func addWorkspaceApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        guard p.runModal() == .OK, let u = p.url, let ws = ensureOnboardingWorkspace() else { return }
        let name = u.deletingPathExtension().lastPathComponent
        let r = Resource(type: .application, name: name, bundleID: Bundle(url: u)?.bundleIdentifier, sortOrder: ws.resources.count)
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        try? ctx.save()
        wsSavedMessage = "Added \(name)"
    }

    private func addWorkspaceFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        guard p.runModal() == .OK, let u = p.url, let ws = ensureOnboardingWorkspace() else { return }
        let r = Resource(type: .folder, name: u.lastPathComponent, path: u.path, sortOrder: ws.resources.count)
        r.securityScopedBookmark = try? u.bookmarkData(options: .withSecurityScope)
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        try? ctx.save()
        wsSavedMessage = "Added \(u.lastPathComponent)"
    }

    private func addWorkspaceURL() {
        var s = wsURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let url = URL(string: s), let host = url.host, let ws = ensureOnboardingWorkspace() else { return }
        let r = Resource(type: .website, name: host, url: s, sortOrder: ws.resources.count)
        r.workspace = ws
        ctx.insert(r)
        ws.resources.append(r)
        try? ctx.save()
        wsURL = ""
        wsSavedMessage = "Added \(host)"
    }
}
