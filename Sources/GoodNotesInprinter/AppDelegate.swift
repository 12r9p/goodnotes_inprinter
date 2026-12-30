import AppKit
import UniformTypeIdentifiers
import ImpositionCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let loginItemManager = LoginItemManager()
    private var activeControllers: [ImpositionWindowController] = []

    private var loginItemMenuItem: NSMenuItem?
    private var quickActionMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // サービスプロバイダとして登録（macOS 標準の「サービス」メニュー用）
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        setupStatusBar()

        // 初回起動時に Finder クイックアクションが未登録なら自動インストール
        if !QuickActionInstaller.isInstalled {
            try? QuickActionInstaller.install()
        }

        // Preview.app などの「共有」メニュー用 Share Extension を登録・有効化
        registerShareExtension()

        // コマンドライン引数で PDF パスが渡された場合に対応
        let pdfArgs = CommandLine.arguments.dropFirst().compactMap { arg -> URL? in
            guard !arg.hasPrefix("-") else { return nil }
            let url = URL(fileURLWithPath: arg)
            return url.pathExtension.lowercased() == "pdf" ? url : nil
        }
        if !pdfArgs.isEmpty {
            openPDFs(pdfArgs)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        var pdfs: [URL] = []
        for url in urls {
            if url.scheme == AppConfig.urlScheme {
                if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                   let path = components.queryItems?.first(where: { $0.name == "path" })?.value {
                    let fileURL = URL(fileURLWithPath: path)
                    if fileURL.pathExtension.lowercased() == "pdf" {
                        pdfs.append(fileURL)
                    }
                }
            } else if url.isFileURL && url.pathExtension.lowercased() == "pdf" {
                pdfs.append(url)
            }
        }
        if !pdfs.isEmpty {
            openPDFs(pdfs)
        }
    }

    // macOS サービス（右クリック → サービス）から呼ばれたときのハンドラ
    @objc func imposePDFService(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        guard let urls = pboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] else {
            return
        }
        let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
        if !pdfs.isEmpty {
            openPDFs(pdfs)
        }
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "rectangle.grid.3x3.fill",
                accessibilityDescription: AppConfig.appName
            )
            button.toolTip = AppConfig.appName
        }

        let menu = NSMenu()
        menu.delegate = self

        let selectPDFItem = NSMenuItem(
            title: "PDFを選択して製版…",
            action: #selector(selectPDFAction),
            keyEquivalent: "o"
        )
        selectPDFItem.target = self
        menu.addItem(selectPDFItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(
            title: "ログイン時に自動起動",
            action: #selector(toggleLoginItemAction),
            keyEquivalent: ""
        )
        loginItem.target = self
        menu.addItem(loginItem)
        self.loginItemMenuItem = loginItem

        let quickActionItem = NSMenuItem(
            title: "Finder右クリックメニューに登録",
            action: #selector(installQuickAction),
            keyEquivalent: ""
        )
        quickActionItem.target = self
        menu.addItem(quickActionItem)
        self.quickActionMenuItem = quickActionItem

        menu.addItem(.separator())

        let updateItem = NSMenuItem(
            title: "アップデートを確認… (v\(GitHubUpdater.shared.currentVersion))",
            action: #selector(checkForUpdatesAction),
            keyEquivalent: "u"
        )
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "\(AppConfig.appName) を終了",
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        loginItemManager.refresh()
        loginItemMenuItem?.state = loginItemManager.isEnabled ? .on : .off
        quickActionMenuItem?.title = QuickActionInstaller.isInstalled
            ? "Finder右クリックメニューを再登録"
            : "Finder右クリックメニューに登録"
    }

    @objc private func selectPDFAction() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "A3製版するPDFファイルを選択してください"

        if panel.runModal() == .OK {
            openPDFs(panel.urls)
        }
    }

    @objc private func toggleLoginItemAction() {
        if let error = loginItemManager.toggle() {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "自動起動の設定を変更できませんでした"
            alert.informativeText = "\(error.localizedDescription)\n\nアプリを /Applications に配置してから再度お試しください。"
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }

    @objc private func installQuickAction() {
        do {
            try QuickActionInstaller.install()
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "Finder右クリックメニューに登録しました"
            alert.informativeText = "FinderでPDFを右クリック →「クイックアクション」→「\(AppConfig.quickActionName)」から実行できます。"
            alert.addButton(withTitle: "OK")
            alert.runModal()
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "登録に失敗しました"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }

    @objc private func checkForUpdatesAction() {
        GitHubUpdater.shared.checkForUpdatesInteractive()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    private func registerShareExtension() {
        let appPath = Bundle.main.bundlePath
        let appexPath = Bundle.main.bundleURL
            .appendingPathComponent("Contents/PlugIns/GoodNotesInprinterShare.appex")
            .path
        guard FileManager.default.fileExists(atPath: appexPath) else { return }

        let lsregister = Process()
        lsregister.executableURL = URL(
            fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        )
        lsregister.arguments = ["-f", "-R", appPath]
        try? lsregister.run()
        lsregister.waitUntilExit()

        let add = Process()
        add.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        add.arguments = ["-a", appexPath]
        try? add.run()
        add.waitUntilExit()

        let enable = Process()
        enable.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        enable.arguments = ["-e", "use", "-i", AppConfig.shareExtensionBundleIdentifier]
        try? enable.run()
    }

    private func openPDFs(_ urls: [URL]) {
        for url in urls {
            do {
                let metadata = try PDFImposer.inspect(url: url)
                var controllerRef: ImpositionWindowController?
                let controller = ImpositionWindowController(metadata: metadata) { [weak self] in
                    guard let self, let ref = controllerRef else { return }
                    self.activeControllers.removeAll { $0 === ref }
                }
                controllerRef = controller
                activeControllers.append(controller)
                controller.showFront()
            } catch {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "PDFを開けませんでした"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
        }
    }
}
