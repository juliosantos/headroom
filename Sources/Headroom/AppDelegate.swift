import AppKit
import HeadroomCore
import notify

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: StatusItemController?
    private var model: HeadroomModel?
    private var refreshToken: Int32 = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = LaunchOptions(arguments: CommandLine.arguments)
        let environment: any QuotaEnvironment = options.demo ? DemoQuotaEnvironment() : NativeQuotaEnvironment()
        let store: any PreferencesStore = options.demo ? InMemoryPreferencesStore() : UserDefaultsPreferencesStore()
        let model = HeadroomModel(environment: environment, store: store)
        if let override = options.iconModeOverride {
            model.preferences.iconMode = override
        }
        let controller = StatusItemController(model: model)
        self.model = model
        self.controller = controller
        model.start()

        // The optional phone server can request a live refresh in the signed-in GUI session.
        if !options.demo, options.screenshotPath == nil, model.config.exportDirectory?.isEmpty == false {
            notify_register_dispatch("user.uid.\(getuid()).com.strml.headroom.refresh", &refreshToken, .main) { [weak model] _ in
                Task { @MainActor in
                    guard let model, model.config.exportDirectory?.isEmpty == false else { return }
                    model.refresh(forceLive: true)
                }
            }
        }

        if let screenshotPath = options.screenshotPath {
            Task {
                await model.refresh(forceLive: false).value
                await model.refreshSpeed(forceSync: false).value
                await model.refreshResetCredits(force: true).value
                try? await Task.sleep(for: .milliseconds(250))
                if let img = controller.snapshotPanelImage(darkMode: !CommandLine.arguments.contains("--light")),
                   let tiff = img.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: screenshotPath))
                }
                NSApp.terminate(nil)
            }
            return
        }

        if options.openPanel {
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                controller.open()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if refreshToken >= 0 { notify_cancel(refreshToken) }
    }
}
