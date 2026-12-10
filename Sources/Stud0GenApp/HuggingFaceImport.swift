import Foundation
import CryptoKit
import H3Core

extension Studio {
    func modelFolder(_ choice: GenerationModel) -> URL {
        if let source = choice.imported { return URL(fileURLWithPath: source.storageRoot) }
        return choice.backend == .h3 ? root : URL(fileURLWithPath: modelsRoot)
    }

    /// Only the explicit model-install action uses the network. Inference remains offline.
    func importHuggingFace(repository: String, revision: String, artifact: HuggingFaceRepository.Artifact) {
        guard libraryHealthy, !busy, !downloading, !checking else { return }
        guard importedModelsHealthy else { error = "Repair imported-models.json before changing imported models. Existing recipes have been preserved."; return }
        if let existing = ModelCatalog.customModels.first(where: { $0.imported?.repository == repository && $0.imported?.revision == revision && $0.imported?.artifact == artifact.rfilename }), existing.missingFiles(in: modelFolder(existing)).isEmpty {
            selectModel(existing.id); downloadStatus = "This checkpoint is already installed. Selected \(existing.name)."; return
        }
        guard let binary = DrawThingsRunner.executable(resources: resources) else { error = "Install the Draw Things CLI before importing models."; return }
        guard let checksum = artifact.lfs?.sha256, checksum.count == 64, checksum.allSatisfy(\.isHexDigit), artifact.bytes > 0 else { error = "Choose a checkpoint with a published SHA-256 and file size."; return }
        do { try ImportedModelInspection.validateSourceName(repository + "/" + artifact.rfilename) }
        catch { self.error = error.localizedDescription; return }
        let sharedModels = URL(fileURLWithPath: modelsRoot)
        importingModel = true; downloading = true; verificationCancelled = false; downloadFraction = 0; downloadStatus = "Preparing Hugging Face download…"
        Task { [self] in
            do {
                let url = try HuggingFaceRepository.downloadURL(repository: repository, revision: revision, artifact: artifact.rfilename)
                let manager = FileManager.default
                let cache = library.root.appendingPathComponent("Downloads/\(checksum)")
                try manager.createDirectory(at: cache, withIntermediateDirectories: true)
                let source = cache.appendingPathComponent(artifact.rfilename)
                let free = (try manager.attributesOfFileSystem(forPath: cache.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
                guard artifact.bytes < Int64.max / 4, free > artifact.bytes * 4 + 512 * 1024 * 1024 else { throw H3Error.invalid("Allow at least four times the source checkpoint size for download, conversion and companion files. Free space on the library drive is insufficient.") }
                if (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) != Int(artifact.bytes) {
                    downloadStatus = "Downloading \(artifact.rfilename) · \(ByteCountFormatter.string(fromByteCount: artifact.bytes, countStyle: .file))"
                    let progress = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                        Task { @MainActor in
                            let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                            self?.downloadFraction = min(0.3, Double(size) / Double(artifact.bytes) * 0.3)
                        }
                    }
                    defer { progress.invalidate() }
                    _ = try await runModelCommand(binary: URL(fileURLWithPath: "/usr/bin/curl"), arguments: ["--fail", "--location", "--proto", "=https", "--proto-redir", "=https", "--retry", "2", "--connect-timeout", "30", "--continue-at", "-", "--output", source.path, url.absoluteString], folder: cache)
                }
                downloadStatus = "Verifying source SHA-256…"; downloadFraction = 0.3
                let hash = Task.detached(priority: .utility) { () throws -> String in
                    let handle = try FileHandle(forReadingFrom: source); defer { try? handle.close() }
                    var digest = SHA256()
                    while let bytes = try handle.read(upToCount: 8 * 1024 * 1024), !bytes.isEmpty { try Task.checkCancellation(); digest.update(data: bytes) }
                    return digest.finalize().map { String(format: "%02x", $0) }.joined()
                }
                hashTask = hash
                let actual = try await hash.value; hashTask = nil
                guard actual == checksum, (try source.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(artifact.bytes) else { throw H3Error.invalid("Source verification failed. The download was preserved at \(source.path); no model was added.") }
                try checkModelInstallCancellation()
                let id = "hf-\(UUID().uuidString.lowercased())"
                let folder = library.root.appendingPathComponent("Models/\(id)")
                try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                let name = "\(repository) · \(artifact.rfilename)"
                let arguments = ["models", "import", source.path, "--models-dir", folder.path, "--name", name, "--offline", "--no-download-missing"]
                downloadStatus = "Inspecting checkpoint architecture…"; downloadFraction = 0.4
                let summary = try await runModelCommand(binary: binary, arguments: arguments + ["--dry-run"], folder: folder)
                let inspection = try ImportedModelInspection(summary: summary, sourceName: name)
                // Reuse only the required companion bytes, off the UI thread.
                // Enumerating an external model drive can block on slow/unavailable volumes.
                let dependencies = inspection.files.filter { $0 != inspection.filename }
                try await Task.detached(priority: .utility) {
                    let manager = FileManager.default
                    for name in dependencies {
                        for filename in [name, name + "-tensordata"] {
                            let existing = sharedModels.appendingPathComponent(filename)
                            if manager.fileExists(atPath: existing.path) {
                                try manager.copyItem(at: existing, to: folder.appendingPathComponent(filename))
                            }
                        }
                    }
                }.value
                try checkModelInstallCancellation()
                downloadStatus = "Converting \(inspection.profileID == "sdxl" ? "SDXL" : "SD 1.x") checkpoint locally…"; downloadFraction = 0.5
                _ = try await runModelCommand(binary: binary, arguments: arguments, folder: folder)
                let custom = folder.appendingPathComponent("custom.json")
                let data = try Data(contentsOf: custom)
                guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], let entry = entries.first(where: { $0["file"] as? String == inspection.filename }) else { throw H3Error.invalid("The engine did not save the imported model specification.") }
                let specification = try JSONSerialization.data(withJSONObject: [entry], options: [.sortedKeys])
                downloadStatus = "Downloading missing companion files…"; downloadFraction = 0.8
                _ = try await runModelCommand(binary: binary, arguments: ["models", "ensure", "--models-dir", folder.path, "--model", inspection.filename, "--include-dependencies"], folder: folder)
                try checkModelInstallCancellation()
                var model = inspection.model(name: name, repository: repository, revision: revision, artifact: artifact.rfilename, sha256: checksum, bytes: artifact.bytes, folder: folder, specification: specification, id: id)
                if let cardURL = URL(string: "https://huggingface.co/\(repository)/raw/\(revision)/README.md") {
                    var request = URLRequest(url: cardURL); request.timeoutInterval = 15
                    if let (bytes, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 {
                        model.imported?.modelCard = String(String(decoding: bytes, as: UTF8.self).prefix(32000))
                    }
                }
                try checkModelInstallCancellation()
                guard model.missingFiles(in: folder).isEmpty else { throw H3Error.invalid("Companion files are still missing. See the install log in \(folder.path). No recipe was added.") }
                let models = ModelCatalog.customModels + [model]
                try ImportedModelStore(root: library.root).save(models)
                ModelCatalog.customModels = models
                selectModel(model.id)
                downloadStatus = "Added \(repository). Model and source provenance saved locally."; downloadFraction = 1
            } catch is CancellationError { downloadStatus = "Model install stopped. Source downloads are kept for resume; existing models are unchanged." }
            catch { self.error = error.localizedDescription; downloadStatus = "Model install needs attention. Existing models are unchanged." }
            importingModel = false; downloading = false; hashTask = nil; downloadProcess = nil
        }
    }

    func updateImportedModel(_ choice: GenerationModel, steps: Int, guidance: Double, notes: String) {
        guard libraryHealthy, !busy, !downloading, !checking else { return }
        guard importedModelsHealthy else { error = "Repair imported-models.json before changing imported models. Existing recipes have been preserved."; return }
        do {
            let updated = try choice.updatingImportedSettings(steps: steps, guidance: guidance, notes: notes)
            let models = ModelCatalog.customModels.map { $0.id == updated.id ? updated : $0 }
            try ImportedModelStore(root: library.root).save(models)
            ModelCatalog.customModels = models
            if modelID == updated.id { selectModel(updated.id) }
            objectWillChange.send()
        } catch { self.error = error.localizedDescription }
    }

    private func checkModelInstallCancellation() throws { if verificationCancelled { throw CancellationError() } }

    private func runModelCommand(binary: URL, arguments: [String], folder: URL) async throws -> String {
        try checkModelInstallCancellation()
        let log = folder.appendingPathComponent("install-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        let task = Process(); task.executableURL = binary; task.arguments = arguments; task.currentDirectoryURL = folder
        task.standardOutput = handle; task.standardError = handle
        var environment = ProcessInfo.processInfo.environment
        for key in Array(environment.keys) where key.hasPrefix("DRAWTHINGS_") || key.hasPrefix("DYLD_") { environment.removeValue(forKey: key) }
        task.environment = environment
        downloadProcess = task
        let code: Int32 = try await withCheckedThrowingContinuation { continuation in
            task.terminationHandler = { ended in try? handle.close(); continuation.resume(returning: ended.terminationStatus) }
            do { try task.run() } catch { try? handle.close(); continuation.resume(throwing: error) }
        }
        downloadProcess = nil
        try checkModelInstallCancellation()
        guard code == 0 else { throw H3Error.invalid("Model installation command exited with code \(code). Read \(log.path) for details. Public, ungated repositories are supported; authentication tokens are not required or stored.") }
        return String(decoding: try Data(contentsOf: log), as: UTF8.self)
    }
}
