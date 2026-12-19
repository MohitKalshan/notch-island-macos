import AppKit

/// Size of the camera housing, or a software notch on Macs without one.
struct NotchGeometry: Equatable {
    var notchSize: CGSize
    var hasHardwareNotch: Bool

    static let fallback = NotchGeometry(notchSize: CGSize(width: 190, height: 32), hasHardwareNotch: false)

    static func make(for screen: NSScreen) -> NotchGeometry {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = notchWidth(screenWidth: screen.frame.width, leftWidth: left.width, rightWidth: right.width)
            return NotchGeometry(notchSize: CGSize(width: width, height: screen.safeAreaInsets.top),
                                 hasHardwareNotch: true)
        }
        let height = max(NSStatusBar.system.thickness, 24)
        return NotchGeometry(notchSize: CGSize(width: fallback.notchSize.width, height: height),
                             hasHardwareNotch: false)
    }

    /// The notch is whatever the two menu bar areas beside it don't cover.
    static func notchWidth(screenWidth: CGFloat, leftWidth: CGFloat, rightWidth: CGFloat) -> CGFloat {
        max(0, screenWidth - leftWidth - rightWidth)
    }
}
