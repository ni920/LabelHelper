import Combine
import LabelCore
import Sparkle
import SwiftUI

@MainActor
final class UpdateCenter: NSObject, ObservableObject, SPUUpdaterDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil
    )
    private var updater: SPUUpdater { controller.updater }
    private var launchCheckPending = true
    private var observation: AnyCancellable?
    @Published private(set) var canCheck = false
    @Published private(set) var lastSuccess = UserDefaults.standard.object(forKey: "lastSuccessfulFeed") as? Date
    @Published private(set) var result = "Noch keine Prüfung in dieser Sitzung"
    @Published private(set) var extensionStatus = ""
    @Published private(set) var bundled = ""
    @Published private(set) var extensionError = false
    @Published private(set) var events = UserDefaults.standard.stringArray(forKey: "updateEvents") ?? []

    var automatic: Bool {
        get { updater.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            updater.automaticallyChecksForUpdates = newValue
        }
    }

    var install: Bool {
        get { updater.automaticallyDownloadsUpdates }
        set {
            objectWillChange.send()
            updater.automaticallyDownloadsUpdates = newValue
        }
    }

    func start() {
        syncFiles()
        observation = updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main).sink { [weak self] in self?.canCheck = $0 }
        controller.startUpdater()
    }

    // Sparkle first resumes pending installs and schedules its own check. Only
    // request a launch check if the scheduler decided to wait instead.
    func updater(_ updater: SPUUpdater, willScheduleUpdateCheckAfterDelay delay: TimeInterval) {
        guard launchCheckPending else { return }
        launchCheckPending = false
        DispatchQueue.main.async { [weak self] in
            guard let self, self.automatic, updater.canCheckForUpdates, !updater.sessionInProgress else { return }
            updater.checkForUpdatesInBackground()
        }
    }

    func check() {
        guard updater.canCheckForUpdates else { return }
        launchCheckPending = false
        controller.checkForUpdates(nil)
    }

    private func log(_ text: String) {
        result = text
        events = Array((["\(Date().formatted(date: .numeric, time: .shortened)) · \(text)"] + events).prefix(10))
        UserDefaults.standard.set(events, forKey: "updateEvents")
    }

    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        launchCheckPending = false
        lastSuccess = Date()
        UserDefaults.standard.set(lastSuccess, forKey: "lastSuccessfulFeed")
        result = "Update-Liste geladen"
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        log("Version \(item.displayVersionString) verfügbar")
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        log("Keine neuere Version verfügbar")
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock: @escaping () -> Void) -> Bool {
        log("Version \(item.displayVersionString) wird beim Beenden installiert")
        return false
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        launchCheckPending = false
        let cause = error as NSError
        // Sparkle also reports the normal "no update" result via this callback.
        if cause.domain == SUSparkleErrorDomain && cause.code == 1001 { return }
        log("Update fehlgeschlagen · \(cause.localizedDescription)")
    }

    func syncFiles() {
        do {
            guard let source = Bundle.main.url(forResource: "BrowserExtension", withExtension: nil) else {
                throw BrowserExtensionSetupError.missingBundle
            }
            bundled = try BrowserExtensionFiles.version(in: source)
            let directory = try BrowserExtensionFiles.defaultDirectory()
            extensionError = false
            guard FileManager.default.fileExists(atPath: directory.path) else {
                extensionStatus = "Noch nicht eingerichtet"
                return
            }
            let changed = try BrowserExtensionFiles.synchronize(from: source, at: directory)
            let installed = try BrowserExtensionFiles.version(in: directory)
            extensionStatus = changed ? "Auf \(installed) aktualisiert · im Browser neu laden" : "Lokale Dateien · \(installed)"
        } catch {
            extensionError = true
            extensionStatus = error.localizedDescription
        }
    }

    func observeTransfer(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        guard let browser = items?.first(where: { $0.name == "browser" })?.value,
              ["chrome", "safari"].contains(browser),
              let version = items?.first(where: { $0.name == "extension" })?.value,
              BrowserExtensionFiles.validVersion(version) else {
            UserDefaults.standard.set(Date(), forKey: "unversionedTransfer")
            objectWillChange.send()
            return
        }
        UserDefaults.standard.set(version, forKey: "extensionVersion." + browser)
        UserDefaults.standard.set(Date(), forKey: "extensionSeen." + browser)
        objectWillChange.send()
    }
}

struct UpdateButton: View {
    @ObservedObject var center: UpdateCenter
    @ObservedObject var store: AppStore
    var body: some View {
        Button("Nach Updates suchen …", action: center.check)
            .disabled(!center.canCheck || store.shippingBusy)
    }
}
