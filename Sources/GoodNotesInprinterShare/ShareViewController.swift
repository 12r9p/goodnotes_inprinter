import AppKit
import UniformTypeIdentifiers
import ImpositionCore

/// Preview.app などの「共有」メニューから呼ばれる Share Extension
@objc(ShareViewController)
final class ShareViewController: NSViewController {
    override func loadView() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 64))
        let label = NSTextField(labelWithString: "GoodNotes Inprinter を起動中…")
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        self.view = view
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        extractPDFsAndOpenMainApp()
    }

    private func extractPDFsAndOpenMainApp() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            finish()
            return
        }

        let providers = items.compactMap { $0.attachments }.flatMap { $0 }
        guard !providers.isEmpty else {
            finish()
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var collectedURLs: [URL] = []

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let url = Self.resolveURL(from: item), url.pathExtension.lowercased() == "pdf" {
                        lock.lock()
                        collectedURLs.append(url)
                        lock.unlock()
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.pdf.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let url = Self.resolveURL(from: item) {
                        lock.lock()
                        collectedURLs.append(url)
                        lock.unlock()
                    } else if let data = item as? Data {
                        let tempURL = FileManager.default.temporaryDirectory
                            .appendingPathComponent("Shared-\(UUID().uuidString).pdf")
                        if (try? data.write(to: tempURL)) != nil {
                            lock.lock()
                            collectedURLs.append(tempURL)
                            lock.unlock()
                        }
                    }
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            self.openInMainApp(urls: collectedURLs)
            self.finish()
        }
    }

    private static func resolveURL(from item: NSSecureCoding?) -> URL? {
        if let url = item as? URL {
            return url
        }
        if let data = item as? Data {
            return URL(dataRepresentation: data, relativeTo: nil)
        }
        if let str = item as? String {
            return URL(string: str) ?? URL(fileURLWithPath: str)
        }
        return nil
    }

    private func openInMainApp(urls: [URL]) {
        guard !urls.isEmpty else { return }

        // ホストアプリのパス（PlugIns/GoodNotesInprinterShare.appex から3階層上が .app）
        let hostAppURL = Bundle.main.bundleURL
            .deletingLastPathComponent() // PlugIns
            .deletingLastPathComponent() // Contents
            .deletingLastPathComponent() // GoodNotes Inprinter.app

        // カスタムURLスキームで渡す（サンドボックス環境でも確実に起動可能）
        for pdfURL in urls {
            var components = URLComponents()
            components.scheme = AppConfig.urlScheme
            components.host = "impose"
            components.queryItems = [
                URLQueryItem(name: "path", value: pdfURL.path)
            ]
            if let schemeURL = components.url {
                NSWorkspace.shared.open(schemeURL)
            } else if FileManager.default.fileExists(atPath: hostAppURL.path) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.open([pdfURL], withApplicationAt: hostAppURL, configuration: config)
            }
        }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
