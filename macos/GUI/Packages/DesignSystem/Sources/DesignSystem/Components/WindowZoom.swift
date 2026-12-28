import AppKit
import SwiftUI

/// A restored, maximized window may have no useful standard frame to zoom
/// back to. Give AppKit a starting frame once, then leave all zooms to it.
/// A restored window may also be wider than the screen: AppKit only fits its height.
public struct WindowZoom: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView { WindowObserver() }
    public func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowObserver: NSView {
        private var prepared = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard !prepared, let window else { return }
            if window.isKeyWindow {
                prepareOnce()
            } else {
                observe(NSWindow.didBecomeKeyNotification, on: window)
            }
        }

        private func observe(_ event: Notification.Name, on window: NSWindow) {
            NotificationCenter.default.addObserver(self, selector: #selector(prepareOnce), name: event, object: window)
        }

        private func stopObserving() {
            for event in [NSWindow.didBecomeKeyNotification, NSWindow.didEndSheetNotification,
                          NSWindow.didEndLiveResizeNotification] {
                NotificationCenter.default.removeObserver(self, name: event, object: nil)
            }
        }

        @objc private func prepareOnce() {
            stopObserving()
            // Wait for SwiftUI to finish restoring the window and its size constraints.
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window, !self.prepared else { return }
                if window.attachedSheet != nil {
                    self.observe(NSWindow.didEndSheetNotification, on: window)
                } else if window.inLiveResize {
                    self.observe(NSWindow.didEndLiveResizeNotification, on: window)
                } else {
                    self.prepared = true
                    WindowZoom.prepare(window)
                }
            }
        }
    }

    @MainActor
    static func prepare(_ window: NSWindow) {
        guard window.styleMask.contains(.resizable), !window.styleMask.contains(.fullScreen),
              let visible = window.screen?.visibleFrame else { return }
        if window.frame.width > visible.width {
            window.setFrame(NSRect(x: visible.minX, y: window.frame.minY,
                                   width: visible.width, height: window.frame.height), display: false)
        }
        guard window.isZoomed else { return }
        let original = window.frame
        guard abs(original.width - visible.width) <= 2, abs(original.height - visible.height) <= 2 else { return }

        let design = window.frameRect(forContentRect: NSRect(origin: .zero, size: OpsekUIScale.baseWindowSize))
        let width = max(window.minSize.width, min(design.width, visible.width * 0.9))
        let height = max(window.minSize.height, min(design.height, visible.height * 0.9))
        guard width < visible.width, height < visible.height else { return }
        let normal = NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2,
                            width: width, height: height).integral
        // Both changes happen in the same run loop turn, before the next draw.
        window.setFrame(normal, display: false)
        window.zoom(nil)
        if window.frame != original { window.setFrame(original, display: false) }
    }
}
