import SwiftData
import SwiftUI

@main
struct RESTmateApp: App {
    @AppStorage("darkMode") private var darkMode = false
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

    var body: some Scene {
        WindowGroup {
            Workspace()
                .preferredColorScheme(darkMode ? .dark : .light)
                .modelContainer(container)
                .frame(minWidth: 950, minHeight: 700)
        }
        .defaultSize(width: 1050, height: 700)

        Settings {
            Form {
                Toggle("Dark Mode", isOn: $darkMode)
                    .toggleStyle(.switch)
            }
            .formStyle(.grouped)
            .frame(width: 360)
            .preferredColorScheme(darkMode ? .dark : .light)
        }
        .windowResizability(.contentSize)
    }
}
