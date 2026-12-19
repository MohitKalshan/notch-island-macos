import AppKit
import SwiftUI

/// Owns the island panel: places it over the notch, keeps it there when
/// displays change, and collapses the island on clicks elsewhere.
@MainActor
final class IslandWindowController {
    private let model: AppModel
    private let panel: IslandPanel
    private var screenObserver: NSObjectProtocol?
    private var outsideClickMonitor: Any?
    private var globalMoveMonitor: Any?
    private var localMoveMonitor: Any?
    /// Frame of the display the island is on, for the menu bar check.
    private var screenFrame: CGRect = .zero
    /// Height of the camera strip; full-screen windows start below it.
    private var screenSafeTop: CGFloat = 0
    private var workspaceObservers: [NSObjectProtocol] = []
    private var visibilityCheck: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
        panel = IslandPanel(contentRect: NSRect(origin: .zero, size: Tokens.Island.canvas))

        let hostingView = NSHostingView(rootView: IslandRootView().environment(model))
        hostingView.sizingOptions = []
        panel.contentView = hostingView

        reposition()
        panel.orderFrontRegardless()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }

        // Mouse monitors need no Accessibility permission (key monitors would).
        // Pointer position for stepping aside in the menu bar. The global
        // monitor sees moves over other apps, the local one moves over our
        // own panel. Mouse monitors need no permission.
        globalMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        localMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.collapse() }
        }

        // Entering or leaving full screen switches Space; switching apps can
        // bring a full-screen app forward. Both are worth a visibility check.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspaceObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleVisibilityCheck() }
            })
        }
        model.onHideInFullScreenChange = { [weak self] in self?.updateVisibility() }
        updateVisibility()
    }

    private func pointerMoved() {
        model.pointerMoved(to: NSEvent.mouseLocation, screen: screenFrame)
    }

    // MARK: Full screen

    /// The Space animation takes a moment, and windows report their final
    /// size only after it, so check twice: soon, then once it has settled.
    private func scheduleVisibilityCheck() {
        visibilityCheck?.cancel()
        visibilityCheck = Task { [weak self] in
            for delay in [0.3, 1.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.updateVisibility()
            }
        }
    }

    private func updateVisibility() {
        let hide = model.hideInFullScreen && Self.isFullScreenActive(on: screenFrame, safeTop: screenSafeTop)
        if hide {
            guard panel.isVisible else { return }
            model.collapse()
            panel.orderOut(nil)
        } else if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    /// True while another app is in full screen on this display. Two signals,
    /// both from window positions and owner names, which need no permission
    /// (only window titles would need Screen Recording):
    ///
    /// 1. Another app's normal window fills the display. On a Mac with a
    ///    notch, a full-screen window starts *below* the camera strip
    ///    (33 pt on a 14" MacBook) and macOS paints that strip black.
    /// 2. The desktop isn't on screen. A full-screen app gets its own Space
    ///    with no wallpaper or desktop; a maximised window doesn't. The menu
    ///    bar can't be used for this: it is still listed in full screen.
    static func isFullScreenActive(on screen: CGRect, safeTop: CGFloat) -> Bool {
        guard screen != .zero,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]],
              let everything = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        // Window bounds use a top-left origin on the main display; NSScreen
        // frames use bottom-left. Convert the display to window coordinates.
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.height
        let display = CGRect(x: screen.minX, y: mainHeight - screen.maxY, width: screen.width, height: screen.height)
        let ownPID = ProcessInfo.processInfo.processIdentifier

        func bounds(of window: [String: Any]) -> CGRect? {
            (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
        }
        func coversDisplay(_ rect: CGRect) -> Bool {
            abs(rect.minX - display.minX) < 1 && abs(rect.minY - display.minY) < 1
                && abs(rect.width - display.width) < 1 && abs(rect.height - display.height) < 1
        }

        // 2. Wallpaper or Finder's desktop on this display means a normal Space.
        let desktopShown = everything.contains { window in
            let owner = window[kCGWindowOwnerName as String] as? String
            let layer = window[kCGWindowLayer as String] as? Int ?? 0
            guard owner == "Wallpaper" || (owner == "Finder" && layer < 0), let rect = bounds(of: window) else { return false }
            return coversDisplay(rect)
        }
        guard !desktopShown else { return false }

        // 1. Another app's window fills the display, from the camera strip down.
        return windows.contains { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  (window[kCGWindowOwnerPID as String] as? Int32) != ownPID,
                  let rect = bounds(of: window)
            else { return false }
            let spansWidth = abs(rect.minX - display.minX) < 1 && abs(rect.width - display.width) < 1
            let reachesBottom = abs(rect.maxY - display.maxY) < 1
            let startsAtTop = rect.minY - display.minY < max(safeTop, 1) + 1
            return spansWidth && reachesBottom && startsAtTop
        }
    }

    /// Centre the canvas on the notch of the built-in display (or the main screen).
    func reposition() {
        let screen = NSScreen.screens.first(where: { $0.auxiliaryTopLeftArea != nil }) ?? NSScreen.main
        guard let screen else { return }
        model.geometry = NotchGeometry.make(for: screen)
        screenFrame = screen.frame
        screenSafeTop = screen.safeAreaInsets.top

        let size = Tokens.Island.canvas
        let origin = NSPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}
