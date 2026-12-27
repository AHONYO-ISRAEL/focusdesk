import AppKit

struct LaunchResult: Identifiable {
    let id = UUID(); let name: String; let error: String?
}

enum ResourceAvailability: Equatable {
    case available
    case unavailable(String)
    case informational

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }
}

/// Opens resources only. It never runs shell commands; a terminal profile just opens Terminal at a folder.
@MainActor struct WorkspaceLauncher {
    func launch(
        _ ws: Workspace,
        only: Set<UUID>? = nil,
        onNewDesktop: Bool = false,
        shouldCancel: (() -> Bool)? = nil
    ) async -> [LaunchResult] {
        if onNewDesktop, let error = await DesktopManager.createAndSwitchToNewDesktop() {
            return [LaunchResult(name: "New desktop", error: error)]
        }

        var out: [LaunchResult] = []
        for r in ws.resources.sorted(by: { $0.sortOrder < $1.sortOrder }) where r.type != .note {
            if shouldCancel?() == true || Task.isCancelled {
                out.append(LaunchResult(name: "Launch sequence", error: "Cancelled by user"))
                break
            }
            if let only, !only.contains(r.id) { continue }
            out.append(LaunchResult(name: r.name, error: await open(r, preferNewInstance: onNewDesktop)))
        }
        return out
    }

    func availability(of r: Resource) -> ResourceAvailability {
        let ws = NSWorkspace.shared
        switch r.type {
        case .note:
            return .informational
        case .application:
            guard let id = r.applicationIdentifier, !id.isEmpty else {
                return .unavailable("Missing app identifier")
            }
            return ws.urlForApplication(withBundleIdentifier: id) != nil
                ? .available
                : .unavailable("App not installed")
        case .file, .folder:
            return resolve(r, refreshStale: false) != nil
                ? .available
                : .unavailable("Missing or inaccessible")
        case .website:
            guard let s = r.url,
                  let url = URL(string: s),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  let host = url.host, !host.isEmpty else {
                return .unavailable("Invalid URL")
            }
            return .available
        case .terminalProfile:
            guard ws.urlForApplication(withBundleIdentifier: "com.apple.Terminal") != nil else {
                return .unavailable("Terminal unavailable")
            }
            return resolve(r, refreshStale: false) != nil
                ? .available
                : .unavailable("Folder not found")
        case .shortcut:
            if let s = r.url, !s.isEmpty, URL(string: s) != nil {
                return .available
            }
            if resolve(r, refreshStale: false) != nil {
                return .available
            }
            return .unavailable("Target not configured")
        }
    }

    func open(_ r: Resource, preferNewInstance: Bool = false) async -> String? {
        let ws = NSWorkspace.shared
        switch r.type {
        case .note: return nil
        case .application:
            guard let id = r.applicationIdentifier, let url = ws.urlForApplication(withBundleIdentifier: id)
            else { return "Application not installed" }
            if !preferNewInstance,
               let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
                running.activate(options: [])
                return nil
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = preferNewInstance
            do { _ = try await ws.openApplication(at: url, configuration: config); return nil }
            catch { return error.localizedDescription }
        case .file, .folder:
            guard let url = resolve(r, refreshStale: true) else { return "Not found or inaccessible" }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return ws.open(url) ? nil : "Could not open"
        case .website:
            guard let s = r.url,
                  let url = URL(string: s),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  let host = url.host, !host.isEmpty
            else { return "Invalid URL" }
            return ws.open(url) ? nil : "Could not open URL"
        case .terminalProfile:
            guard let dir = resolve(r, refreshStale: true),
                  let term = ws.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
            else { return "Directory or Terminal unavailable" }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            do { _ = try await ws.open([dir], withApplicationAt: term, configuration: config); return nil }
            catch { return error.localizedDescription }
        case .shortcut:
            if let s = r.url, !s.isEmpty, let url = URL(string: s) {
                return ws.open(url) ? nil : "Could not open shortcut URL"
            }
            if let url = resolve(r, refreshStale: true) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return ws.open(url) ? nil : "Could not open shortcut target"
            }
            return "Shortcut target not configured"
        }
    }

    private func resolve(_ r: Resource, refreshStale: Bool) -> URL? {
        if let data = r.securityScopedBookmark {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
                if stale && refreshStale,
                   let refreshed = try? u.bookmarkData(options: .withSecurityScope) {
                    r.securityScopedBookmark = refreshed
                    r.updatedAt = .now
                }
                return FileManager.default.fileExists(atPath: u.path) ? u : nil
            }
        }
        guard let p = r.path else { return nil }
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
}
