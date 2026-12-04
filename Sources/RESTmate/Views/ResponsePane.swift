import SwiftUI

struct ResponsePane: View {
    @Environment(\.appTypography) private var typography
    let run: Run?
    @Binding var responseTab: String
    let openHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if let run {
                    statusBadge(run)
                    Divider().frame(height: 16)
                    Text(duration(run))
                    Divider().frame(height: 16)
                    Text("\(run.bytes) B")
                } else {
                    Text("No runs yet").foregroundStyle(.secondary)
                }
                Spacer()
                Button("History", systemImage: "clock", action: openHistory)
                    .disabled(run == nil)
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            Divider()
            if let run {
                VStack(alignment: .leading, spacing: 8) {
                    let tabs = ["Response", "Headers", "Raw"]
                    SegmentedControl(tabs, selection: $responseTab) { tab in
                        tab == "Headers" ? "Headers (\(run.headers.split(separator: "\n").count))" : tab
                    }
                    .frame(width: max(272, typography.size(240)))
                    if run.truncated && responseTab != "Headers" {
                        Text("Truncated preview · first 1 MiB only").foregroundStyle(.orange)
                    }
                    CodeBlock(text: responseTab == "Headers" ? run.headers : display(run, formatted: responseTab == "Response"),
                              json: responseTab == "Response", maxHeight: nil)
                }
                .padding(.horizontal, 14)
                .padding(.top, 7)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WorkspaceColors.panel)
    }
}
