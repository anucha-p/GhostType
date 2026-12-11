import AppKit
import Foundation

/// Checks GitHub Releases for a newer version and tells the user about it.
/// Nothing is downloaded or installed: "Download" opens the release page.
final class UpdateChecker: ObservableObject {
    static let repository = "anucha-p/GhostType"
    static let releasesPage = URL(string: "https://github.com/\(repository)/releases")!
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    @Published var automaticallyChecks: Bool = UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automaticallyChecks, forKey: "autoCheckUpdates")
            if automaticallyChecks { checkIfDue() }
        }
    }
    @Published private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    @Published private(set) var isChecking = false
    /// Set when the last check found a newer release.
    @Published private(set) var availableVersion: String?

    private var skippedVersion: String? {
        get { UserDefaults.standard.string(forKey: "skippedUpdateVersion") }
        set { UserDefaults.standard.set(newValue, forKey: "skippedUpdateVersion") }
    }
    private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Checks shortly after launch if a check is due, then re-evaluates every hour
    /// (menu bar apps tend to run for days).
    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.checkIfDue() }
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            self?.checkIfDue()
        }
    }

    private func checkIfDue() {
        guard automaticallyChecks, !isChecking else { return }
        if let last = lastChecked, Date().timeIntervalSince(last) < Self.checkInterval { return }
        check(userInitiated: false)
    }

    // MARK: - Checking

    private struct Release: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: URL
    }

    /// `userInitiated` checks always report back (up to date / error) and ignore "Skip This Version".
    func check(userInitiated: Bool) {
        guard !isChecking else { return }
        isChecking = true

        var request = URLRequest(url: Self.latestReleaseAPI, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("GhostType/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let result: Result<Release?, Error>
            if let error = error {
                result = .failure(error)
            } else if status == 404 {
                result = .success(nil) // no published releases yet
            } else if status == 200, let data = data {
                result = Result { try JSONDecoder().decode(Release.self, from: data) }
            } else {
                result = .failure(NSError(domain: "GhostType.Update", code: status, userInfo: [
                    NSLocalizedDescriptionKey: "GitHub responded with status \(status).",
                ]))
            }
            DispatchQueue.main.async { self?.finish(result, userInitiated: userInitiated) }
        }.resume()
    }

    private func finish(_ result: Result<Release?, Error>, userInitiated: Bool) {
        isChecking = false
        switch result {
        case .failure(let error):
            if userInitiated { showError(error) }
        case .success(let release):
            lastChecked = Date()
            UserDefaults.standard.set(lastChecked, forKey: "lastUpdateCheck")
            guard let release = release,
                  Self.isVersion(release.tag_name, newerThan: Self.currentVersion) else {
                availableVersion = nil
                if userInitiated { showUpToDate() }
                return
            }
            let version = Self.normalized(release.tag_name)
            availableVersion = version
            if userInitiated || skippedVersion != version {
                showUpdate(release, version: version)
            }
        }
    }

    // MARK: - Versions

    /// "v1.2.0" → "1.2.0"
    static func normalized(_ version: String) -> String {
        var v = version.trimmingCharacters(in: .whitespaces)
        if v.first == "v" || v.first == "V" { v.removeFirst() }
        return v
    }

    /// Numeric comparison; missing parts count as 0, so "1.1" == "1.1.0".
    /// Anything after a "-" (e.g. "1.2.0-beta") is ignored.
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            let core = normalized(s).split(separator: "-").first.map(String.init) ?? ""
            return core.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - Alerts

    private func showUpdate(_ release: Release, version: String) {
        let alert = NSAlert()
        alert.messageText = "GhostType \(version) is available"
        alert.informativeText = "You have version \(Self.currentVersion). Download the new version from GitHub, then replace the app in your Applications folder."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Skip This Version")

        if let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            alert.accessoryView = Self.releaseNotesView(notes)
        }

        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(release.html_url)
        case .alertThirdButtonReturn:
            skippedVersion = version
        default:
            break
        }
    }

    private static func releaseNotesView(_ notes: String) -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 160))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let text = NSTextView(frame: scroll.bounds)
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.textContainerInset = NSSize(width: 6, height: 6)
        text.autoresizingMask = [.width]
        text.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        text.string = notes
        scroll.documentView = text
        return scroll
    }

    private func showUpToDate() {
        let alert = NSAlert()
        alert.messageText = "You're up to date"
        alert.informativeText = "GhostType \(Self.currentVersion) is the latest version."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn't check for updates"
        alert.informativeText = "\(error.localizedDescription)\n\nYou can check the releases page on GitHub instead."
        alert.addButton(withTitle: "Open Releases Page")
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(Self.releasesPage)
        }
    }
}
