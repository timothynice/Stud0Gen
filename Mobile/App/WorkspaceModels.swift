import Foundation
import ReachKit

struct DraftVideoFrame: Codable, Equatable, Identifiable {
    var id = UUID()
    var frameIndex: Int
    var strength = 1.0
}
struct GenerationDraft: Codable, Equatable {
    var prompt = ""
    var negativePrompt = ""
    var modelID = ""
    var kind = "image"
    var width = 768
    var height = 768
    var frames = 49
    var steps = 4
    var guidance = 1.0
    var seed = ""
    var sourceJobID: UUID?
    var extendSeconds: Int?
    var sourceFPS: Int?
    var videoFrames: [DraftVideoFrame]?
    var endImageID: UUID?
    var generateAudio: Bool?
    var cameraMotion: String?

    var videoImageIDs: Set<UUID> { Set((videoFrames ?? []).map(\.id) + [endImageID].compactMap { $0 }) }

    mutating func apply(_ model: ReachRemoteModel) {
        videoFrames = nil; endImageID = nil; cameraMotion = nil; generateAudio = nil
        sourceJobID = nil; extendSeconds = nil; sourceFPS = nil
        modelID = model.id; kind = model.mediaKind.lowercased()
        if !GenerationPresets.supportsNegativePrompt(model.recipeID) { negativePrompt = "" }
        width = model.defaultWidth; height = model.defaultHeight
        frames = model.defaultFrames; steps = model.defaultSteps; guidance = model.defaultGuidance
    }
    func request(referenceID: UUID?) throws -> ReachGenerationRequest {
        guard !modelID.isEmpty, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WorkspaceError.message("Choose a model and describe your idea.")
        }
        guard prompt.utf8.count <= 16_000, negativePrompt.utf8.count <= 16_000 else {
            throw WorkspaceError.message("This prompt is too long. Keep each prompt under 16 KB.")
        }
        let maximum = modelID == "h3" ? 1280 : 2048
        let multiple = modelID == "h3" ? 32 : 64
        guard (128...maximum).contains(width), (128...maximum).contains(height),
              width % multiple == 0, height % multiple == 0 else {
            throw WorkspaceError.message("Use a canvas between 128 and \(maximum) pixels, in multiples of \(multiple).")
        }
        guard (1...100).contains(steps), guidance.isFinite, (0...30).contains(guidance) else {
            throw WorkspaceError.message("Use 1–100 steps and guidance between 0 and 30.")
        }
        if kind == "video", !GenerationPresets.validFrames(modelID).contains(frames) {
            throw WorkspaceError.message("Choose a supported duration for the selected model.")
        }
        if sourceJobID != nil || extendSeconds != nil {
            guard modelID == GenerationPresets.ltx25, sourceJobID != nil, referenceID == nil,
                  let extendSeconds, GenerationPresets.extensionSeconds.contains(extendSeconds) else {
                throw WorkspaceError.message("Choose a supported extension duration.")
            }
        }
        let normalized = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.isEmpty || UInt32(normalized) != nil else {
            throw WorkspaceError.message("Use a seed from 0 to 4294967295, or leave it empty for a random seed.")
        }
        return ReachGenerationRequest(modelID: modelID, prompt: prompt, negativePrompt: negativePrompt,
            width: width, height: height, frames: kind == "video" ? frames : nil,
            steps: steps, guidance: guidance, seed: normalized.isEmpty ? UInt32.random(in: UInt32.min...UInt32.max) : UInt32(normalized), referenceID: referenceID, sourceJobID: sourceJobID, extendSeconds: extendSeconds)
    }
}

enum WorkspaceError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

struct MobileJob: Codable, Identifiable {
    var request: ReachGenerationRequest
    var status: ReachRemoteJob
    var createdAt: Date
    var confirmed: Bool
    // Optional for compatibility with history saved before provenance was tracked.
    var startedOnThisDevice: Bool? = nil
    var macLibraryItem: Bool? = nil
    var id: UUID { request.id }
    var isVideo: Bool {
        switch status.resultExtension?.lowercased() {
        case "png": return false
        case "mp4": return true
        default: return request.sourceJobID != nil || (request.frames ?? 0) > 1
        }
    }
    var hasResult: Bool { status.hasResult }
    var active: Bool { !status.isTerminal }
}

/// Files are scoped by authenticated host fingerprint, never the display name.
struct WorkspaceFiles {
    let root: URL
    func folder(hostID: String) -> URL { root.appendingPathComponent(hostID, isDirectory: true) }
    func output(hostID: String, job: MobileJob) -> URL? {
        guard let ext = job.status.resultExtension?.lowercased(), ["png", "mp4"].contains(ext) else { return nil }
        return folder(hostID: hostID).appendingPathComponent("\(job.id.uuidString).\(ext)")
    }
    func reference(hostID: String, id: UUID) -> URL { folder(hostID: hostID).appendingPathComponent("reference-\(id.uuidString).png") }
    func removeCopies(hostID: String, job: MobileJob) throws {
        // Always consider both known result types, even if a status no longer advertises one.
        let urls = ["png", "mp4"].flatMap { ext -> [URL] in
            let output = folder(hostID: hostID).appendingPathComponent("\(job.id.uuidString).\(ext)")
            return [output, output.appendingPathExtension("part")]
        } + [reference(hostID: hostID, id: job.id)]
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
    func save<T: Encodable>(_ value: T, name: String, hostID: String) throws {
        try write(try JSONEncoder().encode(value), to: folder(hostID: hostID).appendingPathComponent(name))
    }
    func write(_ bytes: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try bytes.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600, .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
    }
    func load<T: Decodable>(_ type: T.Type, name: String, hostID: String) -> T? {
        guard let bytes = try? Data(contentsOf: folder(hostID: hostID).appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: bytes)
    }
}
