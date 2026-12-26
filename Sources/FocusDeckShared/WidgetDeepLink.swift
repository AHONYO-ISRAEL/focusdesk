import Foundation

/// Deep-link scheme and router payload shared between FocusDeck widgets and the main macOS app.
public enum WidgetDeepLink: Equatable, Sendable {
    public static let scheme = "focusdeck"

    case home
    case planning(weekStart: Date? = nil)
    case activity(id: UUID)
    case freeLaunch

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .home:
            components.host = "home"
        case .planning(let weekStart):
            components.host = "planning"
            if let weekStart {
                components.queryItems = [
                    URLQueryItem(name: "week", value: String(Int(weekStart.timeIntervalSince1970)))
                ]
            }
        case .activity(let id):
            components.host = "activity"
            components.path = "/\(id.uuidString)"
        case .freeLaunch:
            components.host = "free-launch"
        }
        return components.url ?? URL(string: "focusdeck://home")!
    }

    public static func parse(_ url: URL) -> WidgetDeepLink? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        switch host {
        case "home", "":
            return .home
        case "planning":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let raw = comps?.queryItems?.first(where: { $0.name == "week" })?.value,
               let ts = Double(raw) {
                return .planning(weekStart: Date(timeIntervalSince1970: ts))
            }
            return .planning(weekStart: nil)
        case "activity":
            let trimmed = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let uuid = UUID(uuidString: trimmed) else { return nil }
            return .activity(id: uuid)
        case "free-launch":
            return .freeLaunch
        default:
            return nil
        }
    }
}
