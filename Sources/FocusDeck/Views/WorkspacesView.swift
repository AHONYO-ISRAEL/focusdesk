import SwiftUI
import SwiftData

struct WorkspacesView: View {
    @Query(sort: \Workspace.name) private var workspaces: [Workspace]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Workspaces").font(.system(size: 28, weight: .bold, design: .rounded))
                ForEach(workspaces) { w in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(w.name).font(.headline)
                        ForEach(w.resources.sorted(by: { $0.sortOrder < $1.sortOrder })) { r in
                            Label(r.name, systemImage: r.type.symbol).foregroundStyle(Theme.textDim)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).card()
                }
                Text("Editing resources (add, reorder, file pickers with bookmarks) arrives in Phase 3.")
                    .font(.caption).foregroundStyle(Theme.textDim)
            }.padding(28)
        }
    }
}

struct SettingsView: View {
    @AppStorage("accentHex") private var accentHex = Theme.accents[0]
    @AppStorage(DesktopManager.launchInNewDesktopKey) private var launchInNewDesktop = true
    @State private var hasAccessibility = DesktopManager.hasAccessibilityPermission

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Settings").font(.system(size: 28, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 10) {
                Text("Accent color").font(.headline)
                HStack(spacing: 12) {
                    ForEach(Theme.accents, id: \.self) { hex in
                        Circle().fill(Color(hex: hex)).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(.white, lineWidth: accentHex == hex ? 2 : 0))
                            .onTapGesture { withAnimation(Theme.spring) { accentHex = hex } }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).card()

            VStack(alignment: .leading, spacing: 10) {
                Text("Workspaces").font(.headline)
                Toggle("Create a new Desktop when launching a workspace", isOn: $launchInNewDesktop)
                HStack {
                    Label(
                        hasAccessibility ? "Accessibility permission granted" : "Accessibility permission required for new Desktop creation",
                        systemImage: hasAccessibility ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(hasAccessibility ? .green : .orange)
                    Spacer()
                    if !hasAccessibility {
                        Button("Grant Access") {
                            DesktopManager.requestAccessibilityPermission()
                            DesktopManager.openAccessibilitySettings()
                        }
                    }
                    Button("Refresh") { hasAccessibility = DesktopManager.hasAccessibilityPermission }
                }
                Text("macOS has no public API to create Spaces directly, so FocusDeck uses Accessibility to open Mission Control, click Add Desktop, switch to it, and launch your resources there. Apps that already have open windows (such as browsers) may still reuse their existing window depending on your macOS Space settings.")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }.frame(maxWidth: .infinity, alignment: .leading).card()

            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { hasAccessibility = DesktopManager.hasAccessibilityPermission }
    }
}
