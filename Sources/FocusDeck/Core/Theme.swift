import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

enum Theme {
    // Caelestia Shell dark-first palette: deep charcoal + purple primary + vibrant secondary accents.
    static let bg = Color(hex: "#090A0F")
    static let surface = Color(hex: "#14151F")
    static let surfaceElevated = Color(hex: "#1B1D2B")
    static let stroke = Color.white.opacity(0.08)
    static let textDim = Color.white.opacity(0.55)
    static let textMuted = Color.white.opacity(0.36)
    static let radius: CGFloat = 18
    static let spring = Animation.spring(response: 0.36, dampingFraction: 0.84)
    static let accents = [
        "#A78BFA", // Purple (primary)
        "#22D3EE", // Cyan
        "#5EEAD4", // Teal
        "#FBBF24", // Amber
        "#F472B6", // Pink
        "#7C9CFF", // Indigo
        "#F87171", // Coral
    ]
    static let primaryHex = accents[0]
}

/// Subtle dotted atmospheric canvas used across FocusDeck (Caelestia Shell aesthetic).
struct DotGridBackground: View {
    var accent: Color = Color(hex: Theme.primaryHex)
    var spacing: CGFloat = 28

    var body: some View {
        ZStack {
            Theme.bg

            RadialGradient(
                colors: [accent.opacity(0.11), .clear],
                center: .topTrailing,
                startRadius: 40,
                endRadius: 560
            )

            RadialGradient(
                colors: [Color(hex: "#22D3EE").opacity(0.06), .clear],
                center: .bottomLeading,
                startRadius: 40,
                endRadius: 480
            )

            Canvas { context, size in
                let dotColor = Color.white.opacity(0.06)
                var y: CGFloat = spacing / 2
                while y < size.height {
                    var x: CGFloat = spacing / 2
                    while x < size.width {
                        let rect = CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8)
                        context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Translucent, layered frosted surface with hairline border and subtle ambient gradient.
struct Card: ViewModifier {
    var tint: Color = .clear
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.80))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.14), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                            .stroke(tint == .clear ? Theme.stroke : tint.opacity(0.24), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.32), radius: 14, y: 8)
    }
}

extension View {
    func card(tint: Color = .clear, padding: CGFloat = 16) -> some View {
        modifier(Card(tint: tint, padding: padding))
    }
}

struct ProgressRing: View {
    var value: Double
    var color: Color
    var lineWidth: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(max(value, 0), 1)
        ZStack {
            Circle().stroke(Color.white.opacity(0.09), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : Theme.spring, value: clamped)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(clamped * 100)) percent")
    }
}

/// Custom tabbed folder silhouette so activities read as tangible visual collections.
struct FolderSilhouette: Shape {
    var tabWidthFraction: CGFloat = 0.40
    var tabHeight: CGFloat = 10
    var cornerRadius: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, rect.height / 3)
        let tabW = rect.width * tabWidthFraction
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: tabW - r * 0.6, y: 0))
        p.addQuadCurve(to: CGPoint(x: tabW + tabHeight * 0.6, y: tabHeight), control: CGPoint(x: tabW, y: 0))
        p.addLine(to: CGPoint(x: rect.width - r, y: tabHeight))
        p.addQuadCurve(to: CGPoint(x: rect.width, y: tabHeight + r), control: CGPoint(x: rect.width, y: tabHeight))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height - r))
        p.addQuadCurve(to: CGPoint(x: rect.width - r, y: rect.height), control: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: r, y: rect.height))
        p.addQuadCurve(to: CGPoint(x: 0, y: rect.height - r), control: CGPoint(x: 0, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: 0, y: 0))
        p.closeSubpath()
        return p
    }
}

/// Reusable translucent folder-like visual tile representing an Activity & its workspace.
struct ActivityFolderTile: View {
    let activity: Activity
    var progress: Double? = nil
    var taskBadge: String? = nil
    var isSelected: Bool = false
    var onOpen: () -> Void
    var onLaunch: () -> Void

    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { Color(hex: activity.accentHex ?? Theme.primaryHex) }
    private var resources: [Resource] {
        (activity.workspace?.resources ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Subtle layered back sheet (tangible folder depth)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(tint.opacity(0.18))
                .padding(.horizontal, 10)
                .offset(y: hover ? -5 : -2)
                .frame(height: 26)

            // Main translucent folder body
            FolderSilhouette()
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(hover ? 0.30 : 0.20), Theme.surface.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    FolderSilhouette()
                        .stroke(
                            isSelected ? tint : tint.opacity(hover ? 0.7 : 0.28),
                            lineWidth: isSelected ? 1.8 : 1
                        )
                )
                .shadow(color: tint.opacity(hover || isSelected ? 0.32 : 0.10), radius: hover ? 18 : 10, y: hover ? 8 : 5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tint.opacity(0.24))
                        Image(systemName: activity.icon ?? "folder.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    .frame(width: 34, height: 34)

                    Spacer()

                    if activity.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(tint.opacity(0.9))
                            .accessibilityLabel("Pinned")
                    }

                    Button(action: onLaunch) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(tint.opacity(hover ? 0.95 : 0.65), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(activity.workspace == nil || resources.filter({ $0.type != .note }).isEmpty)
                    .opacity(hover || isSelected ? 1 : 0.75)
                    .accessibilityLabel("Launch \(activity.title)")
                }
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 2) {
                    Text(activity.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if let taskBadge {
                        Text(taskBadge)
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)
                    } else {
                        Text("\(resources.count) \(resources.count == 1 ? "resource" : "resources")")
                            .font(.caption2)
                            .foregroundStyle(Theme.textDim)
                    }
                }

                Spacer(minLength: 0)

                // Layered resource preview icons + compact progress indicator
                HStack(spacing: 6) {
                    HStack(spacing: -4) {
                        ForEach(Array(resources.prefix(4).enumerated()), id: \.element.id) { _, r in
                            ZStack {
                                Circle().fill(Theme.surfaceElevated)
                                Circle().stroke(Theme.bg, lineWidth: 1)
                                Image(systemName: r.type.symbol)
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(Theme.textDim)
                            }
                            .frame(width: 20, height: 20)
                        }
                    }

                    Spacer()

                    if let progress {
                        HStack(spacing: 4) {
                            ProgressRing(value: progress, color: tint, lineWidth: 2.5)
                                .frame(width: 16, height: 16)
                            Text("\(Int(progress * 100))%")
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .foregroundStyle(Theme.textDim)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .frame(height: 136)
        .scaleEffect(hover && !reduceMotion ? 1.02 : 1)
        .animation(reduceMotion ? nil : Theme.spring, value: hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onOpen)
    }
}
