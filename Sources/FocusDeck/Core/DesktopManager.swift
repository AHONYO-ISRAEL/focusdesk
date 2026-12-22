import AppKit
import ApplicationServices

/// Creates and switches to a new Mission Control Desktop (Space) using macOS Accessibility APIs.
/// macOS provides no public API to create Spaces directly, so this requires Accessibility permission.
@MainActor enum DesktopManager {
    private static let missionControlURL = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
    static let launchInNewDesktopKey = "launchInNewDesktop"

    static var launchInNewDesktop: Bool {
        UserDefaults.standard.object(forKey: launchInNewDesktopKey) as? Bool ?? true
    }

    static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Opens Mission Control, clicks the "add desktop" button, switches to the new Desktop, and waits for the transition.
    /// Returns `nil` on success, or a user-facing error message on failure.
    static func createAndSwitchToNewDesktop() async -> String? {
        guard hasAccessibilityPermission else {
            requestAccessibilityPermission()
            return "Accessibility permission required. Enable it in System Settings → Privacy & Security → Accessibility."
        }

        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return "Could not find Dock process."
        }
        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)

        do {
            _ = try await NSWorkspace.shared.openApplication(at: missionControlURL, configuration: .init())
        } catch {
            return "Could not open Mission Control: \(error.localizedDescription)"
        }

        // Wait for the Mission Control Spaces bar and locate the "add desktop" button.
        guard let addButton = await waitForAddDesktopButton(in: dockElement) else {
            sendEscapeKey()
            return "Could not find Mission Control's Add Desktop button."
        }

        // Search inside the parent/grandparent container of the Add Desktop button to detect the new Space button.
        let spacesContainer = containerForSpaces(around: addButton) ?? dockElement
        let beforeButtons = listButtons(in: spacesContainer, maxDepth: 4)
        let beforeDescriptions = Set(beforeButtons.compactMap(\.description))
        let beforeCount = beforeButtons.count

        let pressAddError = AXUIElementPerformAction(addButton, kAXPressAction as CFString)
        guard pressAddError == .success else {
            sendEscapeKey()
            return "Could not click Add Desktop (AX error \(pressAddError.rawValue))."
        }

        // Wait for the newly created Desktop button to appear in the Spaces bar.
        guard let newDesktopButton = await waitForNewDesktopButton(
            in: spacesContainer,
            addButtonDescription: stringAttribute(kAXDescriptionAttribute, of: addButton),
            beforeDescriptions: beforeDescriptions,
            beforeCount: beforeCount
        ) else {
            sendEscapeKey()
            return "Created a new Desktop, but could not locate it to switch automatically."
        }

        // Brief settle before selecting the new Desktop (selecting a Space exits Mission Control).
        try? await Task.sleep(for: .milliseconds(150))
        let pressSpaceError = AXUIElementPerformAction(newDesktopButton, kAXPressAction as CFString)
        guard pressSpaceError == .success else {
            sendEscapeKey()
            return "Could not switch to the new Desktop (AX error \(pressSpaceError.rawValue))."
        }

        // Allow the Space switch animation to complete before launching apps.
        try? await Task.sleep(for: .milliseconds(650))
        return nil
    }

    // MARK: - Accessibility Helpers

    private struct ButtonSnapshot {
        let element: AXUIElement
        let description: String?
    }

    private static func waitForAddDesktopButton(in root: AXUIElement) async -> AXUIElement? {
        for _ in 0..<25 {
            if let found = findAddDesktopButton(in: root, maxDepth: 8) {
                return found
            }
            try? await Task.sleep(for: .milliseconds(80))
        }
        return nil
    }

    private static func waitForNewDesktopButton(
        in container: AXUIElement,
        addButtonDescription: String?,
        beforeDescriptions: Set<String>,
        beforeCount: Int
    ) async -> AXUIElement? {
        let normalizedAdd = addButtonDescription?.lowercased()
        for _ in 0..<20 {
            let current = listButtons(in: container, maxDepth: 4)
            let candidates = current.filter { snap in
                if let desc = snap.description?.lowercased(), desc == normalizedAdd { return false }
                if let desc = snap.description, isAddDesktopDescription(desc) { return false }
                return true
            }
            if let brandNew = candidates.first(where: { snap in
                guard let d = snap.description, !d.isEmpty else { return false }
                return !beforeDescriptions.contains(d)
            }) {
                return brandNew.element
            }
            if current.count > beforeCount, let last = candidates.last {
                return last.element
            }
            try? await Task.sleep(for: .milliseconds(80))
        }
        return nil
    }

    private static func findAddDesktopButton(in root: AXUIElement, maxDepth: Int) -> AXUIElement? {
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var visited = 0
        let maxNodes = 300

        while !queue.isEmpty && visited < maxNodes {
            let (node, depth) = queue.removeFirst()
            visited += 1

            let role = stringAttribute(kAXRoleAttribute, of: node)
            if role == (kAXButtonRole as String) {
                if let desc = stringAttribute(kAXDescriptionAttribute, of: node), isAddDesktopDescription(desc) {
                    return node
                }
                if let ident = stringAttribute(kAXIdentifierAttribute, of: node), isAddDesktopIdentifier(ident) {
                    return node
                }
            }

            if depth < maxDepth {
                for child in children(of: node) {
                    queue.append((child, depth + 1))
                }
            }
        }
        return nil
    }

    private static func containerForSpaces(around button: AXUIElement) -> AXUIElement? {
        guard let parent = elementAttribute(kAXParentAttribute, of: button) else { return nil }
        // The Add Desktop button often sits beside the AXList of Spaces, so prefer its grandparent when available.
        if let grandparent = elementAttribute(kAXParentAttribute, of: parent) {
            return grandparent
        }
        return parent
    }

    private static func listButtons(in root: AXUIElement, maxDepth: Int) -> [ButtonSnapshot] {
        var result: [ButtonSnapshot] = []
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var visited = 0
        let maxNodes = 200

        while !queue.isEmpty && visited < maxNodes {
            let (node, depth) = queue.removeFirst()
            visited += 1

            if stringAttribute(kAXRoleAttribute, of: node) == (kAXButtonRole as String) {
                let desc = stringAttribute(kAXDescriptionAttribute, of: node)
                    ?? stringAttribute(kAXTitleAttribute, of: node)
                result.append(ButtonSnapshot(element: node, description: desc))
            }

            if depth < maxDepth {
                for child in children(of: node) {
                    queue.append((child, depth + 1))
                }
            }
        }
        return result
    }

    private static func isAddDesktopDescription(_ value: String) -> Bool {
        let lower = value.lowercased()
        return lower == "add desktop" || lower == "add space" || (lower.contains("add") && lower.contains("desktop"))
    }

    private static func isAddDesktopIdentifier(_ value: String) -> Bool {
        let lower = value.lowercased()
        return lower.contains("adddesktop") || lower.contains("add_desktop") || lower.contains("addspace")
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard err == .success, let list = value as? [AXUIElement] else { return [] }
        return list
    }

    private static func elementAttribute(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success else { return nil }
        return value as? String
    }

    private static func sendEscapeKey() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 53, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 53, keyDown: false)
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
