import AppKit
import ImpositionCore

@MainActor
final class ImpositionWindowController: NSWindowController, NSWindowDelegate {
    private var onCloseCallback: (() -> Void)?

    init(metadata: PDFMetadata, onClose: @escaping () -> Void) {
        self.onCloseCallback = onClose

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 290),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = AppConfig.appName
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false

        super.init(window: panel)
        panel.delegate = self

        let contentView = ImpositionContentView(metadata: metadata) { [weak self] in
            self?.close()
        }
        panel.contentView = contentView
        contentView.layoutSubtreeIfNeeded()
        panel.setContentSize(contentView.fittingSize)
        panel.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        let cb = onCloseCallback
        onCloseCallback = nil
        cb?()
    }

    func showFront() {
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}
