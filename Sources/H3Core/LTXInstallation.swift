import Foundation

public enum LTXInstallation {
    public static let revision = "2ab055b98f7590581c56f9e0b2ff55ac56d459b7"
    public static var root: URL {
        if let path = ProcessInfo.processInfo.environment["STUD0GEN_LTX_ROOT"], path.hasPrefix("/") {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share/stud0gen/engines/ltx", isDirectory: true)
    }
    public static var backend: URL { root.appendingPathComponent("source/backend", isDirectory: true) }
    public static var python: URL { backend.appendingPathComponent(".venv/bin/python") }
    public static var models: URL { root.appendingPathComponent("models", isDirectory: true) }
    public static var isReady: Bool {
        let marker = try? String(contentsOf: root.appendingPathComponent("engine-revision.txt"), encoding: .utf8)
        return marker?.trimmingCharacters(in: .whitespacesAndNewlines) == revision
            && FileManager.default.isExecutableFile(atPath: python.path)
            && FileManager.default.fileExists(atPath: backend.appendingPathComponent("ltx2_server.py").path)
            && ModelCatalog.ltx25.missingFiles(in: models).isEmpty
    }
}
