import Foundation
import AppKit
import ImpositionCore

struct GitHubRelease: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlUrl: String
    let assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlUrl = "html_url"
        case assets
    }
}

struct GitHubAsset: Decodable {
    let name: String
    let browserDownloadUrl: String
    let size: Int

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
        case size
    }
}

enum UpdaterError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case noReleaseFound
    case noZipAssetFound
    case notRunningFromAppBundle
    case extractedAppNotFound
    case unzipFailed

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "GitHub API の URL が不正です。"
        case .httpError(let code):
            return "GitHub からの取得に失敗しました (HTTP \(code))。"
        case .noReleaseFound:
            return "GitHub にリリースが見つかりませんでした。"
        case .noZipAssetFound:
            return "リリースに更新用 ZIP ファイルが含まれていません。"
        case .notRunningFromAppBundle:
            return ".app バンドルから起動されていないため自動更新できません。"
        case .extractedAppNotFound:
            return "展開したアーカイブ内に .app が見つかりませんでした。"
        case .unzipFailed:
            return "ダウンロードした ZIP の展開に失敗しました。"
        }
    }
}

@MainActor
final class GitHubUpdater {
    static let shared = GitHubUpdater()

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    private var latestReleaseURL: URL? {
        URL(string: "https://api.github.com/repos/\(AppConfig.githubOwner)/\(AppConfig.githubRepo)/releases/latest")
    }

    func fetchLatestRelease() async throws -> GitHubRelease {
        guard let url = latestReleaseURL else {
            throw UpdaterError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(AppConfig.appName)/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 404 {
                throw UpdaterError.noReleaseFound
            }
            guard (200...299).contains(http.statusCode) else {
                throw UpdaterError.httpError(http.statusCode)
            }
        }
        return try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    /// 更新ボタン押下時のフロー：Release確認 → 新版があれば確認ダイアログ → ダウンロード＆差し替え再起動
    func checkForUpdatesInteractive() {
        Task {
            do {
                let release = try await fetchLatestRelease()
                if VersionComparator.isNewer(release.tagName, than: currentVersion) {
                    promptAndInstall(release: release)
                } else {
                    showInfoAlert(
                        title: "最新バージョンです",
                        message: "現在インストールされているバージョン (v\(currentVersion)) が最新です。"
                    )
                }
            } catch {
                showInfoAlert(
                    title: "アップデートを確認できませんでした",
                    message: error.localizedDescription
                )
            }
        }
    }

    private func promptAndInstall(release: GitHubRelease) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "新しいバージョン (\(release.tagName)) が利用可能です"
        let notes = (release.body?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "GitHub Release から最新版をダウンロードして更新します。"
        alert.informativeText = "現在: v\(currentVersion) → 最新: \(release.tagName)\n\n\(notes)"
        alert.addButton(withTitle: "今すぐ更新")
        alert.addButton(withTitle: "キャンセル")

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        Task {
            do {
                try await downloadAndInstall(release: release)
            } catch {
                showInfoAlert(
                    title: "アップデートに失敗しました",
                    message: error.localizedDescription
                )
            }
        }
    }

    private func downloadAndInstall(release: GitHubRelease) async throws {
        guard Bundle.main.bundlePath.hasSuffix(".app") else {
            throw UpdaterError.notRunningFromAppBundle
        }

        let asset = release.assets.first(where: { $0.name == AppConfig.releaseAssetName })
            ?? release.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
        guard let asset, let downloadURL = URL(string: asset.browserDownloadUrl) else {
            throw UpdaterError.noZipAssetFound
        }

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GoodNotesInprinterUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        let zipURL = workDir.appendingPathComponent(asset.name)
        let (tempDownloadedURL, response) = try await URLSession.shared.download(from: downloadURL)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UpdaterError.httpError(http.statusCode)
        }
        try FileManager.default.moveItem(at: tempDownloadedURL, to: zipURL)

        let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        // ditto で展開（リソースフォーク・シンボリックリンク・実行権限を保持）
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-xk", zipURL.path, extractDir.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else {
            throw UpdaterError.unzipFailed
        }

        let extractedItems = try FileManager.default.contentsOfDirectory(
            at: extractDir,
            includingPropertiesForKeys: nil
        )
        guard let newAppURL = extractedItems.first(where: { $0.pathExtension == "app" }) else {
            throw UpdaterError.extractedAppNotFound
        }

        let currentAppPath = Bundle.main.bundlePath
        let pid = ProcessInfo.processInfo.processIdentifier

        // アプリ終了を待ってから差し替え・再起動するシェルスクリプトを非同期起動
        let scriptURL = workDir.appendingPathComponent("apply_update.sh")
        let script = """
        #!/bin/sh
        PID=\(pid)
        CURRENT_APP=\(shellQuote(currentAppPath))
        NEW_APP=\(shellQuote(newAppURL.path))
        WORK_DIR=\(shellQuote(workDir.path))
        PARENT_DIR=$(dirname "$CURRENT_APP")

        while kill -0 "$PID" 2>/dev/null; do
            sleep 0.2
        done

        if [ -w "$PARENT_DIR" ] && [ -w "$CURRENT_APP" ]; then
            rm -rf "$CURRENT_APP"
            mv "$NEW_APP" "$CURRENT_APP"
            xattr -dr com.apple.quarantine "$CURRENT_APP" 2>/dev/null || true
        else
            /usr/bin/osascript -e "do shell script \\"rm -rf '$CURRENT_APP' && mv '$NEW_APP' '$CURRENT_APP' && xattr -dr com.apple.quarantine '$CURRENT_APP' 2>/dev/null || true\\" with administrator privileges"
        fi

        open -n "$CURRENT_APP"
        rm -rf "$WORK_DIR"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        launcher.arguments = [scriptURL.path]
        try launcher.run()

        NSApp.terminate(nil)
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func showInfoAlert(title: String, message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
