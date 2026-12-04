import SwiftData
import SwiftUI

@main
enum EntryPoint {
    @MainActor
    static func main() {
        if Array(CommandLine.arguments.dropFirst()) == ["--pre-request-script"] {
            ScriptWorker.run()
        } else {
            RESTmateApp.main()
        }
    }
}

struct RESTmateApp: App {
    @AppStorage("darkMode") private var darkMode = false
    @AppStorage("fontSizePercent") private var fontSizePercent = AppTypography.standard
    private var typography: AppTypography { AppTypography(percent: fontSizePercent) }
    private let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Schema(versionedSchema: StoreV2.self), migrationPlan: Migration.self)
            let context = container.mainContext
            for run in try context.fetch(FetchDescriptor<Run>()) where run.pending {
                run.pending = false
                run.error = "Interrupted before completion"
            }
            try context.save()
        } catch {
            fatalError("Cannot open local store: \(error)")
        }
    }

    private func changeFontSize(by step: Int) {
        fontSizePercent = AppTypography(percent: typography.percent + step).percent
    }

    var body: some Scene {
        WindowGroup {
            Workspace()
                .environment(\.appTypography, typography)
                .font(typography.bodyFont)
                .preferredColorScheme(darkMode ? .dark : .light)
                .modelContainer(container)
                .frame(minWidth: 950, minHeight: 700)
        }
        .defaultSize(width: 1050, height: 700)

        .commands {
            CommandMenu("View") {
                Button("Increase Font Size") { changeFontSize(by: AppTypography.step) }
                    .keyboardShortcut("+", modifiers: .command)
                    .disabled(typography.percent == AppTypography.maximum)
                Button("Decrease Font Size") { changeFontSize(by: -AppTypography.step) }
                    .keyboardShortcut("-", modifiers: .command)
                    .disabled(typography.percent == AppTypography.minimum)
                Button("Reset Font Size") { fontSizePercent = AppTypography.standard }
                    .keyboardShortcut("0", modifiers: .command)
                    .disabled(typography.percent == AppTypography.standard)
            }
        }

        Settings {
            Toggle("Dark Mode", isOn: $darkMode)
                .toggleStyle(.switch)
                .frame(width: 320)
                .padding(20)
                .environment(\.appTypography, typography)
                .font(typography.bodyFont)
                .preferredColorScheme(darkMode ? .dark : .light)
        }
        .windowResizability(.contentSize)
    }
}
