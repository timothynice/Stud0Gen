import Foundation
import H3Core

/// Runs a separately installed Draw Things CLI. Model weights stay in their original location.
enum DrawThingsRunner {
    static func executable(resources: URL) -> URL? {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let candidates = [
            ProcessInfo.processInfo.environment["STUD0GEN_DRAWTHINGS_CLI"],
            support.appendingPathComponent("Stud0Gen/Engines/draw-things-cli").path,
            "/opt/homebrew/bin/draw-things-cli", "/usr/local/bin/draw-things-cli"
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    static func arguments(modelFile: String, models: URL, output: URL, prompt: String, negativePrompt: String = "", width: Int, height: Int, seed: UInt32, steps: Int, guidance: Double, frames: Int? = nil, inputImage: String? = nil, strength: Double = 0.75) -> [String] {
        var args = ["generate", "--local", "--offline", "--no-download-missing", "--disable-preview", "--models-dir", models.path, "--model", modelFile, "--prompt", prompt, "--negative-prompt", negativePrompt, "--width", String(width), "--height", String(height), "--seed", String(seed), "--steps", String(steps), "--cfg", String(guidance), "--output", output.path]
        if let frames { args += ["--frames", String(frames), "--video-format", "h264"] }
        if let inputImage, !inputImage.isEmpty { args += ["--image", inputImage, "--strength", String(strength), "--crop"] }
        return args
    }

    static func makeProcess(job: Generation, models: URL, output: URL, resources: URL) throws -> Process {
        guard let binary = executable(resources: resources) else {
            throw H3Error.invalid("Install the local engine with scripts/setup-draw-things.sh, then reopen Stud0Gen.")
        }
        let filename = job.model.filename
        let snapshot = output.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("EngineMetadata")
        let metadata = ProcessInfo.processInfo.environment["STUD0GEN_METADATA_ROOT"].map { URL(fileURLWithPath: $0) } ?? (FileManager.default.fileExists(atPath: snapshot.path) ? snapshot : nil)
        let directory = try prepareModels(models: models, jobFolder: output.deletingLastPathComponent(), importedSpecification: job.model.imported?.engineSpecification, metadataRoot: metadata, requiredFiles: job.model.requiredFiles)
        let task = Process()
        task.executableURL = binary
        task.arguments = arguments(modelFile: filename, models: directory, output: output, prompt: job.prompt, negativePrompt: job.negativePrompt, width: job.width, height: job.height, seed: job.seed, steps: job.steps, guidance: job.guidance, frames: job.mediaKind == .video ? job.frames : nil, inputImage: job.inputImage)
        task.currentDirectoryURL = output.deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        // Explicit flags prohibit remote/cloud execution; avoid inheriting auth or loader overrides.
        for key in Array(environment.keys) where key.hasPrefix("DRAWTHINGS_") || key.hasPrefix("DYLD_") { environment.removeValue(forKey: key) }
        task.environment = environment
        return task
    }

    /// A small per-job view allows the CLI to find custom/community definitions without changing
    /// Draw Things' settings or copying its large checkpoints. The directory is saved with the job.
    static func prepareModels(models: URL, jobFolder: URL, importedSpecification: Data? = nil, metadataRoot: URL? = nil, requiredFiles: [String]? = nil) throws -> URL {
        let manager = FileManager.default
        let data = jobFolder.appendingPathComponent("engine-models/Data", isDirectory: true)
        let directory = data.appendingPathComponent("Documents/Models", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        // Production jobs already know their complete recipe. Avoid enumerating the model
        // drive: macOS privacy mediation can block directory listings on external volumes.
        // Checkpoint sidecars remain adjacent and are linked when the engine uses them.
        var names: [String]
        if let requiredFiles {
            names = requiredFiles
            for name in requiredFiles where name.hasSuffix(".ckpt") {
                let sidecar = name + "-tensordata"
                if !names.contains(sidecar), manager.fileExists(atPath: models.appendingPathComponent(sidecar).path) {
                    names.append(sidecar)
                }
            }
        } else {
            // Compatibility helper for callers without a catalog recipe.
            names = try manager.contentsOfDirectory(atPath: models.path).filter { $0.contains(".ckpt") || $0.hasSuffix(".safetensors") }
        }
        for name in Set(names).sorted() {
            guard !name.isEmpty, name == URL(fileURLWithPath: name).lastPathComponent, name != ".", name != ".." else {
                throw H3Error.invalid("Model recipes must use local filenames.")
            }
            let file = models.appendingPathComponent(name)
            let link = directory.appendingPathComponent(name)
            if let existing = try? manager.destinationOfSymbolicLink(atPath: link.path) {
                guard existing == file.path else { throw H3Error.invalid("The job model view contains an unexpected symbolic link.") }
            } else {
                try manager.createSymbolicLink(at: link, withDestinationURL: file)
            }
        }
        let drawData = metadataRoot ?? manager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers/com.liuliu.draw-things/Data")
        // Local custom specifications take precedence, including the installed FLUX.2 KV variant.
        var specifications: [[String: Any]] = []
        let sources = importedSpecification == nil ? [drawData.appendingPathComponent("Documents/Models/custom.json"), models.appendingPathComponent("custom.json")] : []
        for source in sources where manager.fileExists(atPath: source.path) {
            if let bytes = try? Data(contentsOf: source), let entries = try? JSONSerialization.jsonObject(with: bytes) as? [[String: Any]] {
                for entry in entries {
                    if let file = entry["file"] as? String { specifications.removeAll { $0["file"] as? String == file } }
                    specifications.append(entry)
                }
            }
        }
        if let importedSpecification, let entries = try JSONSerialization.jsonObject(with: importedSpecification) as? [[String: Any]] {
            for entry in entries {
                if let file = entry["file"] as? String { specifications.removeAll { $0["file"] as? String == file } }
                specifications.append(entry)
            }
        }
        try JSONSerialization.data(withJSONObject: specifications, options: [.prettyPrinted, .sortedKeys]).write(to: directory.appendingPathComponent("custom.json"), options: .atomic)
        let cache = data.appendingPathComponent("Library/Caches/net", isDirectory: true)
        try manager.createDirectory(at: cache, withIntermediateDirectories: true)
        for name in (importedSpecification == nil ? ["models.json", "configs.json", "loras.json"] : []) {
            let source = drawData.appendingPathComponent("Library/Caches/net/\(name)")
            if manager.fileExists(atPath: source.path), let bytes = try? Data(contentsOf: source) { try bytes.write(to: cache.appendingPathComponent(name), options: .atomic) }
        }
        if importedSpecification == nil, let bytes = try? Data(contentsOf: models.appendingPathComponent("custom_lora.json")) { try bytes.write(to: directory.appendingPathComponent("custom_lora.json"), options: .atomic) }
        return directory
    }
}
