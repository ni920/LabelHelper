import AppKit
import LabelCore

struct Company: Identifiable, Codable {
    let id: String
    var name: String
}

@MainActor
final class Companies: ObservableObject {
    @Published private(set) var profiles: [Company]
    @Published private(set) var store: AppStore
    @Published var error: String?
    private let registry: UserDefaults
    private let primary: ApplicationDataLocation
    private let namespace: String

    init(registry: UserDefaults = .standard, location: ApplicationDataLocation? = nil) {
        self.registry = registry
        primary = location ?? ApplicationDataManager.prepareDefaultLocation()
        namespace = Bundle.main.bundleIdentifier ?? "LabelHelper"
        let saved = registry.data(forKey: "companies.v1").flatMap { try? JSONDecoder().decode([Company].self, from: $0) }
        let sender = registry.string(forKey: "senderName") ?? ""
        profiles = saved ?? [Company(id: "default", name: sender.isEmpty ? "Meine Firma" : sender)]
        store = AppStore(defaults: registry, location: primary)
        if saved == nil { persist() }
        if let id = registry.string(forKey: "currentCompany"), id != "default" { activate(id) }
    }

    var current: String { profiles.first { $0.id == store.companyID }?.name ?? "Meine Firma" }

    private func persist() {
        registry.set(try? JSONEncoder().encode(profiles), forKey: "companies.v1")
    }

    private func context(_ id: String) throws -> (UserDefaults, ApplicationDataLocation) {
        if id == "default" { return (registry, primary) }
        guard UUID(uuidString: id) != nil, let prefs = UserDefaults(suiteName: namespace + ".company." + id)
        else { throw CocoaError(.fileReadCorruptFile) }
        let parent = primary.rootURL.deletingLastPathComponent().appendingPathComponent("LabelHelper-Firmen")
            .appendingPathComponent(id)
        let location = ApplicationDataManager.prepareLocation(in: parent)
        guard location.warning == nil else { throw CocoaError(.fileWriteUnknown) }
        return (prefs, location)
    }

    func activate(_ id: String, settings: Bool = false) {
        guard id != store.companyID, profiles.contains(where: { $0.id == id }), store.canSwitchCompany else { return }
        do {
            let (prefs, location) = try context(id)
            let next = AppStore(defaults: prefs, companyID: id, location: location, printer: store.bluetooth)
            if settings {
                next.openSettings(.companies)
            } else if store.selection == .settings {
                next.openSettings(store.settingsSection)
            }
            registry.set(id, forKey: "currentCompany")
            store = next
        } catch { self.error = error.localizedDescription }
    }

    func save(_ input: String, create: Bool, archive: CompanyArchive? = nil) {
        guard store.canSwitchCompany else { return }
        let title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 80,
              !profiles.contains(where: { ($0.id != store.companyID || create) && $0.name.localizedCaseInsensitiveCompare(title) == .orderedSame })
        else { error = "Bitte einen eindeutigen Firmennamen mit maximal 80 Zeichen wählen."; return }
        if create {
            let id = UUID().uuidString
            do {
                let (prefs, location) = try context(id)
                if let catalog = archive?.catalog {
                    let target = location.rootURL.appendingPathComponent("Produktprofil.json")
                    try catalog.write(to: target, options: .withoutOverwriting)
                    _ = try ProductProfile.load(from: target)
                }
                if let archive { archive.settings.forEach { prefs.set($0.value, forKey: $0.key) } }
                else { prefs.set(title, forKey: "senderName") }
                profiles.append(Company(id: id, name: title))
                persist()
                activate(id, settings: true)
            } catch { self.error = error.localizedDescription }
        } else if let i = profiles.firstIndex(where: { $0.id == store.companyID }) {
            profiles[i].name = title
            persist()
        }
    }

    func receive(_ url: URL) -> Bool {
        if profiles.count > 1 {
            let destination = store
            let alert = NSAlert()
            alert.messageText = "Etsy-Import für „\(current)“ übernehmen?"
            alert.informativeText = "Die Erweiterung liefert keine sichere Firmenzuordnung. Bei einer anderen Firma zuerst das Profil wechseln."
            alert.addButton(withTitle: "Übernehmen")
            alert.addButton(withTitle: "Abbrechen")
            guard alert.runModal() == .alertFirstButtonReturn, store === destination else { return false }
        }
        return store.handleIncomingURL(url)
    }
}
