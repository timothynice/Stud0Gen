import Foundation
import ReachKit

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

    mutating func apply(_ model: ReachRemoteModel) {
        modelID = model.id; kind = model.mediaKind.lowercased()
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
        guard (64...4096).contains(width), (64...4096).contains(height), width % 64 == 0, height % 64 == 0 else {
            throw WorkspaceError.message("Use a canvas between 64 and 4096 pixels, in multiples of 64.")
        }
        guard (1...150).contains(steps), guidance.isFinite, (0...30).contains(guidance) else {
            throw WorkspaceError.message("Use 1–150 steps and guidance between 0 and 30.")
        }
        if kind == "video" {
            let valid: Bool
            if modelID.contains("ltx") { valid = (9...257).contains(frames) && (frames - 1) % 8 == 0 }
            else if modelID.contains("wan") { valid = (5...257).contains(frames) && (frames - 1) % 4 == 0 }
            else if modelID == "h3" { valid = [22, 56, 124].contains(frames) }
            else { valid = (1...257).contains(frames) }
            guard valid else { throw WorkspaceError.message("This frame count isn’t valid for the selected model. Restore the model defaults or choose a supported count.") }
        }
        let normalized = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.isEmpty || UInt32(normalized) != nil else {
            throw WorkspaceError.message("Use a seed from 0 to 4294967295, or leave it empty for a random seed.")
        }
        return ReachGenerationRequest(modelID: modelID, prompt: prompt, negativePrompt: negativePrompt,
            width: width, height: height, frames: kind == "video" ? frames : nil,
            steps: steps, guidance: guidance, seed: normalized.isEmpty ? UInt32.random(in: UInt32.min...UInt32.max) : UInt32(normalized), referenceID: referenceID)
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
    var id: UUID { request.id }
    var isVideo: Bool { status.resultExtension == "mp4" || request.frames != nil }
    var hasResult: Bool { status.hasResult }
    var active: Bool { !status.isTerminal }
}

/// Files are scoped by authenticated host fingerprint, never the display name.
struct WorkspaceFiles {
    let root: URL
    func folder(hostID: String) -> URL { root.appendingPathComponent(hostID, isDirectory: true) }
    func output(hostID: String, job: MobileJob) -> URL? {
        guard let ext = job.status.resultExtension, ["png", "mp4"].contains(ext) else { return nil }
        return folder(hostID: hostID).appendingPathComponent("\(job.id.uuidString).\(ext)")
    }
    func reference(hostID: String, id: UUID) -> URL { folder(hostID: hostID).appendingPathComponent("reference-\(id.uuidString).png") }
    func removeCopies(hostID: String, job: MobileJob) throws {
        // Always consider both known result types, even if a status no longer advertises one.
        let urls = ["png", "mp4"].map { folder(hostID: hostID).appendingPathComponent("\(job.id.uuidString).\($0)") }
            + [reference(hostID: hostID, id: job.id)]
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
