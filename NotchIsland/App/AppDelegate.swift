import AppKit

/// Creates the island window once the app has launched. SwiftUI scenes can't
/// place a window over the menu bar, so this part stays in AppKit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var islandController: IslandWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        islandController = IslandWindowController(model: model)
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }
}
