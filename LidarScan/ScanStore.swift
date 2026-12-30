import Foundation
import Observation

enum ScanKind: String {
    case object = "Objekt"
    case room = "Raum"
    var icon: String { self == .object ? "cube" : "house" }
}

struct Scan: Identifiable, Hashable {
    let url: URL
    let date: Date
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var icon: String { (name.hasPrefix(ScanKind.room.rawValue) ? ScanKind.room : .object).icon }
}

/// Fertige Modelle liegen als USDZ im Dokumente-Ordner (auch in der Dateien-App sichtbar).
@MainActor @Observable
final class ScanStore {
    private(set) var scans: [Scan] = []

    init() { reload() }

    func reload() {
        let keys: [URLResourceKey] = [.creationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: .documentsDirectory, includingPropertiesForKeys: keys)) ?? []
        scans = files
            .filter { $0.pathExtension.lowercased() == "usdz" }
            .map { url in
                let date = (try? url.resourceValues(forKeys: Set(keys)))?.creationDate
                return Scan(url: url, date: date ?? .distantPast)
            }
            .sorted { $0.date > $1.date }
    }

    func delete(_ scan: Scan) throws {
        try FileManager.default.removeItem(at: scan.url)
        reload()
    }

    static func newModelURL(_ kind: ScanKind) -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return .documentsDirectory.appending(path: "\(kind.rawValue) \(f.string(from: Date())).usdz")
    }
}
