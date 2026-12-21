import Foundation
import Darwin

public enum ControlAction: String, Codable { case generate, cancel }

/// Stable JSON request shared by the native app and command-line clients.
public struct ControlRequest: Codable, Identifiable, Equatable {
    public var id: UUID
    public var action: ControlAction
    public var targetID: UUID?
    public var modelID: String
    public var prompt: String
    public var negativePrompt: String
    public var width: Int?
    public var height: Int?
    public var frames: Int?
    public var steps: Int?
    public var guidance: Double?
    public var seed: UInt32?
    public var inputImage: String?
    public var videoInputs: VideoInputs?
    public var inputVideo: String?
    public var extendSeconds: Int?
    public var mode: String?
    public init(id: UUID = UUID(), action: ControlAction = .generate, targetID: UUID? = nil, modelID: String = "sdxl", prompt: String = "", negativePrompt: String = "", width: Int? = nil, height: Int? = nil, frames: Int? = nil, steps: Int? = nil, guidance: Double? = nil, seed: UInt32? = nil, inputImage: String? = nil, inputVideo: String? = nil, videoInputs: VideoInputs? = nil, extendSeconds: Int? = nil, mode: String? = nil) {
        self.id = id; self.action = action; self.targetID = targetID; self.modelID = modelID; self.prompt = prompt; self.negativePrompt = negativePrompt
        self.width = width; self.height = height; self.frames = frames; self.steps = steps; self.guidance = guidance; self.seed = seed; self.inputImage = inputImage; self.inputVideo = inputVideo; self.videoInputs = videoInputs; self.extendSeconds = extendSeconds; self.mode = mode
    }
    private enum CodingKeys: String, CodingKey { case id, action, targetID, modelID, prompt, negativePrompt, width, height, frames, steps, guidance, seed, inputImage, inputVideo, extendSeconds, mode, videoInputs }
    private struct AnyKey: CodingKey {
        var stringValue: String; var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    public init(from decoder: Decoder) throws {
        let all = try decoder.container(keyedBy: AnyKey.self)
        let allowed: Set<String> = ["id", "action", "targetID", "modelID", "prompt", "negativePrompt", "width", "height", "frames", "steps", "guidance", "seed", "inputImage", "inputVideo", "extendSeconds", "mode", "videoInputs"]
        let unknown = all.allKeys.map(\.stringValue).filter { !allowed.contains($0) }
        guard unknown.isEmpty else { throw H3Error.invalid("Unknown request fields: " + unknown.sorted().joined(separator: ", ")) }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        action = try c.decodeIfPresent(ControlAction.self, forKey: .action) ?? .generate
        targetID = try c.decodeIfPresent(UUID.self, forKey: .targetID)
        modelID = try c.decodeIfPresent(String.self, forKey: .modelID) ?? "sdxl"
        prompt = try c.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        negativePrompt = try c.decodeIfPresent(String.self, forKey: .negativePrompt) ?? ""
        width = try c.decodeIfPresent(Int.self, forKey: .width); height = try c.decodeIfPresent(Int.self, forKey: .height)
        frames = try c.decodeIfPresent(Int.self, forKey: .frames); steps = try c.decodeIfPresent(Int.self, forKey: .steps)
        guidance = try c.decodeIfPresent(Double.self, forKey: .guidance); seed = try c.decodeIfPresent(UInt32.self, forKey: .seed)
        videoInputs = try c.decodeIfPresent(VideoInputs.self, forKey: .videoInputs)
        inputVideo = try c.decodeIfPresent(String.self, forKey: .inputVideo)
        extendSeconds = try c.decodeIfPresent(Int.self, forKey: .extendSeconds)
        inputImage = try c.decodeIfPresent(String.self, forKey: .inputImage); mode = try c.decodeIfPresent(String.self, forKey: .mode)
    }
    public func validate() throws {
        if action == .cancel { guard targetID != nil else { throw H3Error.invalid("A cancel request requires targetID.") }; return }
        _ = try generation()
    }
    public func generation() throws -> Generation {
        guard action == .generate else { throw H3Error.invalid("Only generate requests produce a generation.") }
        guard let model = ModelCatalog.model(id: modelID) else { throw H3Error.invalid("Unknown modelID: \(modelID). Use stud0gen models.") }
        if let inputImage, !inputImage.isEmpty, !inputImage.hasPrefix("/") { throw H3Error.invalid("inputImage must be an absolute local file path.") }
        if model.backend == .h3 {
            if let mode, !["Fast · 4 steps", "Base · 49 steps"].contains(mode) { throw H3Error.invalid("H3 mode must be Fast · 4 steps or Base · 49 steps.") }
            if let steps, ![4, 49].contains(steps) { throw H3Error.invalid("H3 supports 4 or 49 steps.") }
        }
        let selectedMode = mode ?? (model.backend == .h3 && steps == 49 ? "Base · 49 steps" : "Fast · 4 steps")
        let selectedSteps = model.backend == .h3 ? (selectedMode.hasPrefix("Fast") ? 4 : 49) : (steps ?? model.defaultSteps)
        if model.backend == .h3, let steps, steps != selectedSteps {
            throw H3Error.invalid("H3 steps and mode disagree. Use 4 steps with Fast or 49 steps with Base.")
        }
        var job = Generation(prompt: prompt, width: width ?? model.defaultWidth, height: height ?? model.defaultHeight, frames: frames ?? model.defaultFrames, seed: seed ?? 42, mode: selectedMode, modelID: modelID, negativePrompt: negativePrompt, steps: selectedSteps, guidance: guidance ?? model.defaultGuidance, fps: model.fps, inputImage: inputImage ?? "")
        job.videoInputs = videoInputs
        job.id = id; job.inputVideo = inputVideo; job.extendSeconds = extendSeconds
        try job.validate()
        return job
    }
}

public struct ControlStatus: Codable, Identifiable, Equatable {
    public var id: UUID
    public var state: String
    public var detail: String
    public var updated: Date
    public var output: String?
    public var preview: String?
    public var thumbnail: String?
    public var modelID: String?
    public var queuePosition: Int?
    public var elapsed: Double?
    public var isTerminal: Bool { ["Completed", "Failed", "Rejected", "Cancelled", "Interrupted", "Preview failed", "Imported"].contains(state) }
    public init(id: UUID, state: String, detail: String = "", updated: Date = Date(), output: String? = nil, preview: String? = nil, thumbnail: String? = nil, modelID: String? = nil, queuePosition: Int? = nil, elapsed: Double? = nil) {
        self.id = id; self.state = state; self.detail = detail; self.updated = updated; self.output = output; self.preview = preview; self.thumbnail = thumbnail; self.modelID = modelID; self.queuePosition = queuePosition; self.elapsed = elapsed
    }
    public init(generation: Generation) {
        self.init(id: generation.id, state: generation.state, detail: generation.detail, output: generation.output.isEmpty ? nil : generation.output, preview: generation.preview.isEmpty ? nil : generation.preview, thumbnail: generation.thumbnail.isEmpty ? nil : generation.thumbnail, modelID: generation.modelID, elapsed: generation.elapsed)
    }
}

public struct ControlHealth: Codable, Equatable {
    public var updated: Date
    public var engineAvailable: Bool
    public var protocolVersion: Int
    public init(updated: Date = Date(), engineAvailable: Bool, protocolVersion: Int = 1) {
        self.updated = updated; self.engineAvailable = engineAvailable; self.protocolVersion = protocolVersion
    }
    public var isFresh: Bool { protocolVersion == 1 && abs(updated.timeIntervalSinceNow) < 5 }
}

/// Requests and status records are private files. Only the app writes generation history.
public struct ControlStore {
    public let root: URL
    public init(root: URL) { self.root = root }
    public var control: URL { root.appendingPathComponent("control", isDirectory: true) }
    public var requests: URL { control.appendingPathComponent("requests", isDirectory: true) }
    public var statuses: URL { control.appendingPathComponent("status", isDirectory: true) }
    public var heartbeatURL: URL { control.appendingPathComponent("health.json") }
    public var health: ControlHealth? { (try? Data(contentsOf: heartbeatURL)).flatMap { try? Self.decoder.decode(ControlHealth.self, from: $0) } }
    public var controlReady: Bool { appRunning && health?.isFresh == true }
    public func writeHeartbeat(engineAvailable: Bool) throws { try write(ControlHealth(engineAvailable: engineAvailable), to: heartbeatURL) }
    public static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }
    public static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
    public func prepare() throws {
        for folder in [control, requests, statuses] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        }
    }
    public func requestURL(id: UUID) -> URL { requests.appendingPathComponent(id.uuidString + ".json") }
    public func statusURL(id: UUID) -> URL { statuses.appendingPathComponent(id.uuidString + ".json") }
    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try prepare()
        try Self.encoder.encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func writeRequest(_ request: ControlRequest) throws { try request.validate(); try write(request, to: requestURL(id: request.id)) }
    public func writeStatus(_ status: ControlStatus) throws { try write(status, to: statusURL(id: status.id)) }
    public func pendingRequestFiles() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: requests.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: requests, includingPropertiesForKeys: [.creationDateKey]).filter { $0.pathExtension == "json" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return a == b ? $0.lastPathComponent < $1.lastPathComponent : a < b
        }
    }
    public func readRequest(at url: URL) throws -> ControlRequest { try Self.decoder.decode(ControlRequest.self, from: Data(contentsOf: url)) }
    public func removeRequest(id: UUID) throws { let url = requestURL(id: id); if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
    public func status(id: UUID) throws -> ControlStatus? {
        let job = try LibraryStore(root: root).load().first(where: { $0.id == id }).map { ControlStatus(generation: $0) }
        if let job, job.isTerminal { return job }
        let url = statusURL(id: id)
        if FileManager.default.fileExists(atPath: url.path) { return try Self.decoder.decode(ControlStatus.self, from: Data(contentsOf: url)) }
        if let job { return job }
        if FileManager.default.fileExists(atPath: requestURL(id: id).path) { return ControlStatus(id: id, state: "Queued", detail: "Waiting for the native app") }
        return nil
    }
    public var appRunning: Bool {
        let fd = open(root.appendingPathComponent(".library.lock").path, O_RDWR)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { flock(fd, LOCK_UN); return false }
        return errno == EWOULDBLOCK
    }
}
