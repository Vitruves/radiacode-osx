import SwiftUI

/// Sets the language before anything else runs: the first translated string fixes it for the whole launch.
@main
enum Main {
    static func main() {
        AppLanguage.apply()
        PlotTheme.migrate()
        RadiactiveApp.main()
    }
}

struct RadiactiveApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        // A single Window (not a WindowGroup): closing it quits the app and releases the device.
        Window("Radiactive", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 1180, minHeight: 760)
                .task { model.start() }
        }
        .defaultSize(width: 1480, height: 940)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(model: model) }

        Window("Nucléides", id: "nuclides") {
            NuclideView(model: model)
                .frame(minWidth: 900, minHeight: 560)
        }
        .defaultSize(width: 1100, height: 680)

        Window("Bibliothèque de raies", id: "library") {
            LibraryList(model: model)
                .frame(minWidth: 380, minHeight: 420)
        }
        .defaultSize(width: 440, height: 720)

        Window("Aide de Radiactive", id: "help") {
            HelpView()
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 900, height: 680)

        Window("Appareil", id: "device") {
            DeviceView(controller: model.device)
                .frame(minWidth: 520, minHeight: 600)
        }
        .defaultSize(width: 620, height: 820)

        Settings { SettingsView(model: model) }
    }
}

