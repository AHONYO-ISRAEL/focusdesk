import SwiftUI
import SwiftData

struct WorkspacesView: View {
    @Query(sort: \Workspace.name) private var workspaces: [Workspace]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Workspaces").font(.system(size: 28, weight: .bold, design: .rounded))
                if workspaces.isEmpty {
                    Text("No workspaces yet. Create an activity and open it to add apps, folders, files, websites, notes, terminal folders, or shortcuts.")
                        .font(.callout)
                        .foregroundStyle(Theme.textDim)
                        .card()
                } else {
                    ForEach(workspaces) { w in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(w.name).font(.headline)
                            if let summary = w.summary, !summary.isEmpty {
                                Text(summary).font(.caption).foregroundStyle(Theme.textDim)
                            }
                            ForEach(w.resources.sorted(by: { $0.sortOrder < $1.sortOrder })) { r in
                                Label(r.name, systemImage: r.type.symbol).foregroundStyle(Theme.textDim)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
            }
            .padding(28)
        }
    }
}
