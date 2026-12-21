import Foundation
import Darwin

public final class LibraryLease {
    private let descriptor: Int32
    public init(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fd = open(root.appendingPathComponent(".library.lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw H3Error.invalid("Could not open the generation library lock.") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw H3Error.invalid("This library is already open in another Stud0Gen instance. Close that instance before generating here.") }
        descriptor = fd
    }
    deinit { flock(descriptor, LOCK_UN); close(descriptor) }
}

public enum H3Error: LocalizedError {
    case invalid(String)
    public var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
public struct Generation: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var created = Date()
    public var prompt: String
    public var width: Int
    public var height: Int
    public var frames: Int
    public var seed: UInt32
    public var mode: String
    public var modelID: String = "h3"
    public var negativePrompt: String = ""
    public var steps: Int = 4
    public var guidance: Double = 1
    public var fps: Int = 24
    public var inputImage: String = ""
    public var videoInputs: VideoInputs?
    public var inputVideo: String?
    public var extendSeconds: Int?
    public var model: GenerationModel { ModelCatalog.model(id: modelID) ?? ModelCatalog.h3 }
    public var mediaKind: MediaKind { model.mediaKind }
    public var state = "Queued"
    public var detail = "Waiting"
    public var elapsed: Double = 0
    public var output: String = ""
    public var preview: String = ""
    public var thumbnail: String = ""
    public init(prompt: String, width: Int = 384, height: Int = 256, frames: Int = 56, seed: UInt32 = 42, mode: String = "Fast · 4 steps", modelID: String = "h3", negativePrompt: String = "", steps: Int = 4, guidance: Double = 1, fps: Int = 24, inputImage: String = "") {
        self.prompt = prompt; self.width = width; self.height = height; self.frames = frames; self.seed = seed; self.mode = mode
        self.modelID = modelID; self.negativePrompt = negativePrompt; self.steps = steps; self.guidance = guidance; self.fps = fps; self.inputImage = inputImage
    }
    public func validate() throws {
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw H3Error.invalid("Describe what you want to create.") }
        guard prompt.utf8.count <= 8000 else { throw H3Error.invalid("Please keep the prompt under 8,000 bytes.") }
        guard let model = ModelCatalog.model(id: modelID) else { throw H3Error.invalid("Select an available model.") }
        if let videoInputs {
            guard model.backend == .ltxDesktop else { throw H3Error.invalid("Advanced frame inputs require LTX 2.5.") }
            try videoInputs.validate(startImage: inputImage, frames: frames, extending: inputVideo != nil)
        }
        let maximum = model.backend == .h3 ? 1280 : 2048
        let multiple = model.backend == .h3 ? 32 : 64
        guard width >= 128, height >= 128, width <= maximum, height <= maximum, width % multiple == 0, height % multiple == 0 else { throw H3Error.invalid("Dimensions must be multiples of \(multiple) between 128 and \(maximum).") }
        if model.isVideo, !GenerationPresets.validFrames(modelID).contains(frames) {
            throw H3Error.invalid("Choose a supported video duration.")
        }
        if model.backend == .ltxDesktop {
            guard GenerationPresets.ltx25Canvases.contains("\(width) × \(height)"), fps == 24,
                  steps == model.defaultSteps, guidance == model.defaultGuidance else {
                throw H3Error.invalid("LTX 2.5 uses its canvas presets, 24 fps and fixed Fast sampling.")
            }
        }
        if inputVideo != nil || extendSeconds != nil {
            guard model.backend == .ltxDesktop, inputImage.isEmpty, let path = inputVideo, path.hasPrefix("/"),
                  ["mp4", "mov"].contains(URL(fileURLWithPath: path).pathExtension.lowercased()),
                  (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                  let extendSeconds,
                  GenerationPresets.extensionSeconds.contains(extendSeconds) else {
                throw H3Error.invalid("Choose a completed video and a supported extension duration.")
            }
        }
        guard steps >= 1, steps <= 100, guidance.isFinite, guidance >= 0, guidance <= 30 else { throw H3Error.invalid("Use 1–100 steps and guidance between 0 and 30.") }
        guard (1...60).contains(fps) else { throw H3Error.invalid("Frame rate must be between 1 and 60 fps.") }
        if !inputImage.isEmpty {
            guard model.supportsInputImage else { throw H3Error.invalid("This model does not support reference images.") }
            guard FileManager.default.fileExists(atPath: inputImage) else { throw H3Error.invalid("The reference image is missing. Choose it again.") }
        }
    }
    private enum CodingKeys: String, CodingKey {
        case id, created, prompt, width, height, frames, seed, mode, state, detail, elapsed, output, preview, thumbnail
        case modelID, negativePrompt, steps, guidance, fps, inputImage, inputVideo, extendSeconds, videoInputs
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        created = try values.decode(Date.self, forKey: .created)
        prompt = try values.decode(String.self, forKey: .prompt)
        width = try values.decode(Int.self, forKey: .width)
        height = try values.decode(Int.self, forKey: .height)
        frames = try values.decode(Int.self, forKey: .frames)
        seed = try values.decode(UInt32.self, forKey: .seed)
        mode = try values.decode(String.self, forKey: .mode)
        state = try values.decode(String.self, forKey: .state)
        detail = try values.decode(String.self, forKey: .detail)
        elapsed = try values.decode(Double.self, forKey: .elapsed)
        output = try values.decode(String.self, forKey: .output)
        preview = try values.decode(String.self, forKey: .preview)
        thumbnail = try values.decode(String.self, forKey: .thumbnail)
        modelID = try values.decodeIfPresent(String.self, forKey: .modelID) ?? "h3"
        negativePrompt = try values.decodeIfPresent(String.self, forKey: .negativePrompt) ?? ""
        steps = try values.decodeIfPresent(Int.self, forKey: .steps) ?? (mode.hasPrefix("Fast") ? 4 : 49)
        guidance = try values.decodeIfPresent(Double.self, forKey: .guidance) ?? 1
        fps = try values.decodeIfPresent(Int.self, forKey: .fps) ?? 24
        inputImage = try values.decodeIfPresent(String.self, forKey: .inputImage) ?? ""
        videoInputs = try values.decodeIfPresent(VideoInputs.self, forKey: .videoInputs)
        inputVideo = try values.decodeIfPresent(String.self, forKey: .inputVideo)
        extendSeconds = try values.decodeIfPresent(Int.self, forKey: .extendSeconds)
    }
    public func arguments(models: URL, output: URL, ram: Int, vram: Int) -> [String] {
        var args = ["-m", models.appendingPathComponent("h3").path, "-p", prompt, "-s", "\(width),\(height)", "-f", "\(frames)", "-r", "\(seed)", "-l", mode.hasPrefix("Fast") ? "5" : "50", "--ram-budget", "\(ram)", "--vram-budget", "\(vram)", "-o", output.path]
        if mode.hasPrefix("Fast") { args += ["--lora", models.appendingPathComponent("adapters/pi_h3_4step_adapter/diffusion_pytorch_model.safetensors").path] }
        return args
    }
}
public struct ModelFile: Codable {
    public var path: String
    public var size: Int64
    public var url: String
    public var sha256: String?
}
public struct LibraryStore {
    public let root: URL
    public init(root: URL) { self.root = root }
    public var index: URL { root.appendingPathComponent("generations.json") }
    public func load() throws -> [Generation] {
        guard FileManager.default.fileExists(atPath: index.path) else { return [] }
        return try JSONDecoder().decode([Generation].self, from: Data(contentsOf: index))
    }
    public func save(_ items: [Generation]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(items).write(to: index, options: .atomic)
    }
}
public struct RuntimeProgress {
    public struct Sampling: Equatable {
        public let completed: Int
        public let total: Int
        public var fraction: Double { Double(completed) / Double(total) }
        public var label: String { "Sampling · step \(completed) of \(total) · \(Int(fraction * 100))%" }
    }

    /// Only step counters from known inference messages; dimensions and timings aren't progress.
    public static func sampling(_ line: String) -> Sampling? {
        let patterns = [
            #"(?i)^\s*(?:DiT\s+|Sampling\.{0,3}\s*|step\s*[=:]?\s*)(\d+)\s*/\s*(\d+)\b"#,
            #"^\s*(?:100|[0-9]{1,2})%\|[^|\n]*\|\s*(\d+)\s*/\s*(\d+)\s*\["#
        ]
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern),
                  let match = expression.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let completedRange = Range(match.range(at: 1), in: line),
                  let totalRange = Range(match.range(at: 2), in: line),
                  let completed = Int(line[completedRange]), let total = Int(line[totalRange]),
                  total > 0, completed >= 0, completed <= total else { continue }
            return Sampling(completed: completed, total: total)
        }
        return nil
    }

    public static func stage(_ line: String) -> String? {
        let lower = line.lowercased()
        if lower.contains("running denoising loop") { return "Sampling video & audio" }
        if lower.contains("building transformer") { return "Loading video model" }
        if lower.contains("prompt encoding complete") { return "Preparing video" }
        if lower.contains("text encoder") || lower.contains("text_encoder") { return "Encoding prompt" }
        if lower.contains("dit load") || lower.contains("transformer load") || lower.contains("loading dit") { return "Loading video model" }
        if lower.contains("step ") || lower.contains("step=") { return line.trimmingCharacters(in: .whitespacesAndNewlines) }
        if lower.contains("vae") && (lower.contains("decode") || lower.contains("load")) { return "Decoding video & audio" }
        return nil
    }
}
