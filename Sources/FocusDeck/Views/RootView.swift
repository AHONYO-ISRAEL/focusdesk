import SwiftUI
import SwiftData

enum Section: String, CaseIterable, Identifiable {
    case home = "Home", plan = "Plan", workspaces = "Workspaces", history = "History", settings = "Settings"
    var id: String { rawValue }
    var symbol: String { ["house.fill", "calendar", "square.stack.3d.up.fill", "clock.arrow.circlepath", "gearshape.fill"][Section.allCases.firstIndex(of: self)!] }
}

struct RootView: View {
    @State private var section: Section = .home
    @State private var selected: Activity?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 6) {
                ForEach(Section.allCases) { s in
                    Button { withAnimation(Theme.spring) { section = s; selected = nil } } label: {
                        Label(s.rawValue, systemImage: s.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(section == s ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(section == s ? Color.accentColor : Theme.textDim)
                    }.buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(14).padding(.top, 28).frame(width: 190)
            .background(Theme.surface.opacity(0.6))

            Group {
                switch section {
                case .home:
                    if let a = selected { ActivityDetailView(activity: a, back: { withAnimation(Theme.spring) { selected = nil } }) }
                    else { HomeView(onSelect: { a in withAnimation(Theme.spring) { selected = a } }) }
                case .plan: WeekPlannerView()
                case .workspaces: WorkspacesView()
                case .history: HistoryView()
                case .settings: SettingsView()
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}

struct PlaceholderView: View {
    let title: String; let note: String
    var body: some View {
        VStack(spacing: 6) { Text(title).font(.title2.bold()); Text(note).foregroundStyle(Theme.textDim) }
    }
}
