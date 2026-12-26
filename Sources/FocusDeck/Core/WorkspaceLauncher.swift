import AppKit

struct LaunchResult: Identifiable {
    let id = UUID(); let name: String; let error: String?
}

/// Opens resources only. It never runs shell commands; a terminal profile just opens Terminal at a folder.
@MainActor struct WorkspaceLauncher {
    func launch(_ ws: Workspace, only: Set<UUID>? = nil, onNewDesktop: Bool = false) async -> [LaunchResult] {
        if onNewDesktop, let error = await DesktopManager.createAndSwitchToNewDesktop() {
            return [LaunchResult(name: "New desktop", error: error)]
        }

        var out: [LaunchResult] = []
        for r in ws.resources.sorted(by: { $0.sortOrder < $1.sortOrder }) where r.type != .note {
            if let only, !only.contains(r.id) { continue }
            out.append(LaunchResult(name: r.name, error: await open(r, preferNewInstance: onNewDesktop)))
        }
        return out
    }

    func open(_ r: Resource, preferNewInstance: Bool = false) async -> String? {
        let ws = NSWorkspace.shared
        switch r.type {
        case .note: return nil
        case .application:
            guard let id = r.applicationIdentifier, let url = ws.urlForApplication(withBundleIdentifier: id)
            else { return "Application not installed" }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = preferNewInstance
            do { _ = try await ws.openApplication(at: url, configuration: config); return nil }
            catch { return error.localizedDescription }
        case .file, .folder:
            guard let url = resolve(r) else { return "Not found or inaccessible" }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return ws.open(url) ? nil : "Could not open"
        case .website:
            guard let s = r.url, let url = URL(string: s), ["http", "https"].contains(url.scheme?.lowercased())
            else { return "Invalid URL" }
            return ws.open(url) ? nil : "Could not open URL"
        case .terminalProfile:
            guard let dir = resolve(r), let term = ws.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
            else { return "Directory or Terminal unavailable" }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            do { _ = try await ws.open([dir], withApplicationAt: term, configuration: config); return nil }
            catch { return error.localizedDescription }
        case .shortcut:
            if let s = r.url, !s.isEmpty, let url = URL(string: s) {
                return ws.open(url) ? nil : "Could not open shortcut URL"
            }
            if let url = resolve(r) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return ws.open(url) ? nil : "Could not open shortcut target"
            }
            return "Shortcut target not configured"
        }
    }

    private func resolve(_ r: Resource) -> URL? {
        if let data = r.securityScopedBookmark {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) { return u }
        }
        guard let p = r.path else { return nil }
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
}
