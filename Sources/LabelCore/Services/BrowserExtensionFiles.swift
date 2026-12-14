import Foundation

public enum BrowserExtensionSetupError: LocalizedError {
    case unmanaged
    case missingBundle
    case invalidManifest
    case cleanupFailed(preparation: String, cleanup: String)

    public var errorDescription: String? {
        switch self {
        case .unmanaged:
            "Der Erweiterungsordner enthält fremde Dateien oder Verknüpfungen. Bitte den Ordner vor dem Aktualisieren prüfen."
        case .missingBundle:
            "Die Erweiterungsdateien fehlen in dieser App. Bitte die vollständige Label-Helper-App aus dem Release installieren."
        case .invalidManifest:
            "Die mitgelieferte Browser-Erweiterung ist unvollständig oder ungültig. Bitte Label Helper erneut installieren."
        case let .cleanupFailed(preparation, cleanup):
            "Die Vorbereitung ist fehlgeschlagen: \(preparation) Temporäre Dateien konnten nicht entfernt werden: \(cleanup)"
        }
    }
}

public enum BrowserExtensionFiles {
    public static let resourcePaths = [
        "manifest.json", "etsy-order.js", "content.js", "update-worker.js", "README.md",
        "icons/icon-16.png", "icons/icon-32.png", "icons/icon-48.png", "icons/icon-128.png"
    ]

    public static func defaultDirectory() throws -> URL {
        ApplicationDataManager.prepareDefaultLocation().rootURL
            .appendingPathComponent("BrowserExtension", isDirectory: true)
    }

    public static func version(in directory: URL) throws -> String {
        let data = try Data(contentsOf: directory.appendingPathComponent("manifest.json"))
        guard let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              manifest["manifest_version"] as? Int == 3,
              let version = manifest["version"] as? String, validVersion(version) else {
            throw BrowserExtensionSetupError.invalidManifest
        }
        return version
    }

    public static func validVersion(_ value: String) -> Bool {
        value.utf8.count <= 23 && value.range(of: #"^[0-9]{1,5}(\.[0-9]{1,5}){0,3}\z"#, options: .regularExpression) != nil
    }

    /// Never create a new installation, downgrade, or replace a user-owned folder on launch.
    @discardableResult
    public static func synchronize(from source: URL, at destination: URL) throws -> Bool {
        let manager = FileManager.default
        guard manager.fileExists(atPath: destination.path) else { return false }
        for folder in ["", "icons"] {
            let url = folder.isEmpty ? destination : destination.appendingPathComponent(folder)
            guard manager.fileExists(atPath: url.path) else { continue }
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw BrowserExtensionSetupError.unmanaged }
            for file in try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey]) {
                let name = file.lastPathComponent
                if folder.isEmpty && name == "icons" { continue }
                let path = folder.isEmpty ? name : "icons/" + name
                let info = try file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
                guard info.isSymbolicLink != true, info.isRegularFile == true,
                      resourcePaths.contains(path) || name == ".DS_Store" else { throw BrowserExtensionSetupError.unmanaged }
            }
        }
        let installed = try version(in: destination)
        let bundled = try version(in: source)
        guard installed.compare(bundled, options: .numeric) == .orderedAscending else { return false }
        let oldData = try Data(contentsOf: destination.appendingPathComponent("manifest.json"))
        let old = try JSONSerialization.jsonObject(with: oldData) as? [String: Any]
        guard old?["name"] as? String == "Label Helper für Etsy" else { throw BrowserExtensionSetupError.unmanaged }
        try prepare(from: source, at: destination)
        return true
    }

    /// Keeps the unpacked extension at a stable path, independent of app updates.
    @discardableResult
    public static func prepare(from source: URL, at destination: URL) throws -> URL {
        let files = try resourcePaths.map { path in
            (path: path, data: try Data(contentsOf: source.appendingPathComponent(path)))
        }
        guard let manifestData = files.first(where: { $0.path == "manifest.json" })?.data,
              let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any],
              manifest["manifest_version"] as? Int == 3,
              let version = manifest["version"] as? String, validVersion(version) else {
            throw BrowserExtensionSetupError.invalidManifest
        }

        let manager = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try manager.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".BrowserExtension-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: staging.appendingPathComponent("icons"), withIntermediateDirectories: true)
            for file in files {
                try file.data.write(to: staging.appendingPathComponent(file.path), options: .atomic)
            }
            if manager.fileExists(atPath: destination.path) {
                let values = try destination.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else {
                    throw CocoaError(.fileWriteFileExists)
                }
                _ = try manager.replaceItemAt(destination, withItemAt: staging)
            } else {
                try manager.moveItem(at: staging, to: destination)
            }
        } catch {
            let preparationError = error
            if manager.fileExists(atPath: staging.path) {
                do {
                    try manager.removeItem(at: staging)
                } catch {
                    throw BrowserExtensionSetupError.cleanupFailed(
                        preparation: preparationError.localizedDescription, cleanup: error.localizedDescription)
                }
            }
            throw preparationError
        }
        return destination
    }
}
